# frozen_string_literal: true

# 未付款訂單追蹤：客服聯絡未付款／付款失敗的客人，並看聯絡後 7 天內有沒有回來買。
# 資料在匯入訂單檔時自動分流進來（UnpaidOrders::Ingest），匯入後 UnpaidOrders::Resolve 比對有沒有付掉。
class UnpaidOrdersController < ApplicationController
  PER_PAGE = 50
  TABS = [
    ["pending",       "待聯絡",         %w[pending]],
    ["contacted",     "已聯絡・等結果", %w[contacted]],
    ["recovered",     "聯絡後回來買",   %w[recovered]],
    ["not_recovered", "聯絡後沒回來",   %w[not_recovered late_paid]],
    ["self_paid",     "聯絡前自己付了", %w[self_paid]],
    ["expired",       "沒聯絡・沒回來", %w[expired]],
    ["skipped",       "不聯絡",         %w[given_up excluded]]
  ].freeze

  before_action :load_case, only: %i[contact give_up reopen]

  def index
    UnpaidCase.refresh_time_statuses!
    @tab = TABS.find { |t| t[0] == params[:tab] } || TABS.first
    @reason = params[:reason].presence_in(UnpaidCase::REASONS)

    base = UnpaidCase.all
    base = base.where(reason: @reason) if @reason
    @counts = base.group(:status).count

    scope = base.where(status: @tab[2])
    @total = scope.count
    @total_pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @total_pages)
    order = @tab[0] == "pending" ? { first_ordered_at: :desc } : { case_date: :desc, first_ordered_at: :desc }
    @cases = scope.order(order).offset((@page - 1) * PER_PAGE).limit(PER_PAGE)
                  .includes(:unpaid_orders, :contacted_by, contacts: :user).to_a
    @history = purchase_history(@cases)
    @last_import = ImportRun.where(kind: "paid_orders_workbook").where.not(finished_at: nil).maximum(:finished_at)
  end

  def results
    UnpaidCase.refresh_time_statuses!
    @months = UnpaidCase.distinct.pluck(Arel.sql("TO_CHAR(case_date, 'YYYY-MM')")).sort.reverse
    @month = params[:month].presence_in(@months)
    scope = UnpaidCase.where.not(status: "excluded")
    if @month
      d = Date.strptime(@month, "%Y-%m")
      scope = scope.where(case_date: d..d.end_of_month)
    end
    @all = scope.includes(:contacted_by).to_a
    @overall = summarize(@all)
    @by_reason = UnpaidCase::REASONS.map { |r| [r, summarize(@all.select { |c| c.reason == r })] }
                                    .reject { |_, s| s[:cases].zero? }
    # 週報／月報：依未付款那天分週（週一開始）或分月，不受上面月份篩選影響
    @period = params[:period] == "week" ? "week" : "month"
    every = UnpaidCase.where.not(status: "excluded").to_a
    @periods = every.group_by { |c| @period == "week" ? c.case_date.beginning_of_week : c.case_date.beginning_of_month }
                    .sort_by { |start, _| start }.reverse
                    .map { |start, cs| [start, summarize(cs)] }
    @by_staff = @all.select(&:contacted_at).group_by { |c| c.contacted_by&.username || "（未記錄）" }
                    .map { |name, cs| [name, summarize(cs)] }.sort_by { |_, s| -s[:contacted] }
  end

  def contact
    c = @case.contacts.build(contact_params.merge(user: current_user, contacted_at: Time.current))
    if c.save
      @case.update!(contacted_at: @case.contacted_at || c.contacted_at,
                    contacted_by: @case.contacted_by || current_user,
                    contact_count: @case.contact_count + 1,
                    last_contact_result: c.result,
                    given_up: false)
      @case.refresh_status!
      redirect_back fallback_location: unpaid_orders_path, notice: "已記錄聯絡：#{@case.customer_name}（#{c.channel}・#{c.result}）"
    else
      redirect_back fallback_location: unpaid_orders_path, alert: "沒存成功：#{c.errors.full_messages.join('、')}"
    end
  end

  def give_up
    @case.update!(given_up: true)
    @case.refresh_status!
    redirect_back fallback_location: unpaid_orders_path, notice: "#{@case.customer_name} 標為不用聯絡"
  end

  def reopen
    @case.update!(given_up: false)
    @case.refresh_status!
    redirect_back fallback_location: unpaid_orders_path, notice: "#{@case.customer_name} 已移回#{@case.status_label}"
  end

  private

  def load_case
    @case = UnpaidCase.find(params[:id])
  end

  def contact_params
    params.require(:contact).permit(:channel, :result, :note)
  end

  # 這筆未付款之前買過幾次、最後一次已付款是哪天（判斷新客／舊客）
  def purchase_history(cases)
    return {} if cases.empty?

    # 每張已付款訂單一列：email、訂單號碼、訂單日期
    rows = ShoplineOrder.valid_paid.where(email: cases.map(&:email).uniq)
                        .group(:email, :order_number).pluck(:email, :order_number, Arel.sql("MIN(order_date)"))
    by_email = rows.group_by(&:first)
    cases.to_h do |c|
      cutoff = c.first_ordered_at || c.case_date.in_time_zone
      before = Array(by_email[c.email]).select { |_, no, date|
        t = UnpaidOrders::Ingest.ordered_at_for(no)
        t ? t < cutoff : date.to_date < c.case_date
      }
      [c.id, { orders: before.size, last_paid: before.map { |r| r[2].to_date }.max }]
    end
  end

  # 成效口徑：
  #   聯絡組 = 有聯絡、且已過 7 天或已付款（還在等結果的不算進分母）
  #   對照組 = 沒聯絡、下單當天沒自己付掉的（當天付掉的根本不需要聯絡），7 天內自己回來的比例
  def summarize(cases)
    contacted = cases.select(&:contacted_at)
    done = contacted.select { |c| %w[recovered not_recovered late_paid].include?(c.status) }
    recovered = contacted.select { |c| c.status == "recovered" }
    control = cases.reject(&:contacted_at).select { |c|
      c.status == "expired" || (c.status == "self_paid" && c.paid_at && c.paid_at.to_date > c.case_date &&
                                c.paid_at <= c.first_ordered_at + UnpaidCase::WINDOW)
    }
    control_back = control.select { |c| c.status == "self_paid" }
    {
      cases: cases.size,
      amount: cases.sum { |c| c.amount.to_f },
      same_day_self_paid: cases.count { |c| c.status == "self_paid" && !c.contacted_at && c.paid_at && c.paid_at.to_date == c.case_date },
      contacted: contacted.size,
      waiting: contacted.count { |c| c.status == "contacted" },
      done: done.size,
      recovered: recovered.size,
      recovered_amount: recovered.sum { |c| c.paid_amount.to_f },
      rate: done.empty? ? nil : (recovered.size * 100.0 / done.size).round(1),
      control: control.size,
      control_back: control_back.size,
      control_rate: control.empty? ? nil : (control_back.size * 100.0 / control.size).round(1),
      pending: cases.count { |c| c.status == "pending" },
      # 有回來付款的全部人（客服救回＋自己付掉＋聯絡後超過 7 天才買）
      back: cases.count(&:paid_order_number),
      back_amount: cases.select(&:paid_order_number).sum { |c| c.paid_amount.to_f },
      self_paid: cases.count { |c| c.status == "self_paid" },
      self_paid_amount: cases.select { |c| c.status == "self_paid" }.sum { |c| c.paid_amount.to_f }
    }
  end
end

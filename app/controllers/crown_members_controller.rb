# frozen_string_literal: true

# 皇冠會員專區：💎 鑽石／👑 黃金皇冠、本月未達標、已取消的歷史紀錄（規則見 CrownMember，CrownMemberSync 每次匯入訂單後重算）
class CrownMembersController < ApplicationController
  PER_PAGE = 50
  TZ = "Asia/Taipei"
  RECENT_MONTHS = 4
  VIEWS = {
    "today"   => "📋 今天要跟進",
    "diamond" => "💎 鑽石皇冠",
    "gold"    => "👑 黃金皇冠",
    "urgent"  => "⚠️ 本月沒達標就降級／取消",
    "lapsed"  => "已取消（歷史紀錄）"
  }.freeze

  def index
    @today = Time.current.in_time_zone(TZ).to_date
    @current = @today.beginning_of_month
    @view = VIEWS.key?(params[:view]) ? params[:view] : "today"
    @level = params[:level].to_s.strip

    urgent = CrownMember.current.where("cardinality(missed_months) >= ?", CrownMember::GRACE_MONTHS)
    today_queue = follow_up_queue(urgent)
    tiers = CrownMember.group(:tier).count
    @done_today = done_today_count(today_queue)
    @counts = { "today" => today_queue.count, "diamond" => tiers["diamond"].to_i, "gold" => tiers["gold"].to_i,
                "urgent" => urgent.count, "lapsed" => tiers[nil].to_i }

    scope = case @view
            when "today"   then today_queue
            when "urgent"  then urgent
            when "lapsed"  then CrownMember.lapsed
            else CrownMember.where(tier: @view)
            end
    @levels = scope.joins(:shopline_customer).group("COALESCE(NULLIF(shopline_customers.membership_level, ''), '一般會員')").count
    if @level.present?
      scope = scope.joins(:shopline_customer)
      scope = @level == "一般會員" ? scope.where(shopline_customers: { membership_level: [nil, "", "一般會員"] }) : scope.where(shopline_customers: { membership_level: @level })
    end
    scope = @view == "lapsed" ? scope.order(gold_last_month: :desc, gold_longest: :desc) : scope.order(Arel.sql("tier = 'diamond' DESC, cardinality(missed_months) DESC"), streak: :desc, gold_longest: :desc)

    @total = scope.count
    @total_pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @total_pages)
    @members = scope.includes(shopline_customer: :customer_profile).offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a

    ids = @members.map(&:shopline_customer_id)
    @month_keys = (0...RECENT_MONTHS).map { |i| @current << (RECENT_MONTHS - 1 - i) }
    @spend = monthly_spend(ids, @month_keys)
    @last_orders = last_orders(ids)
    @crown_gifts = PrGift.confirmed.where(shopline_customer_id: ids, kind: PrGift::CROWN_KIND).recent_first.group_by(&:shopline_customer_id)
    @follow_ups = CrownFollowUp.where(shopline_customer_id: ids).includes(:user).recent_first.group_by(&:shopline_customer_id)
    @prep = CrownFollowUpPrep.call(@members.map(&:shopline_customer), today: @today)
    # 每位客人還有哪幾款吃法表回訪日到了（要到吃法表頁記回訪紀錄才會離開今天的清單）
    @eating_due = EatingFollowUp.latest_per_product.where("next_on <= ?", @today).where(shopline_customer_id: ids)
                                .pluck(:shopline_customer_id, :product_key)
                                .group_by(&:first).transform_values { |rs| rs.map(&:last).uniq }
    @eating = CustomerEatingSchedule.where(shopline_customer_id: ids).pluck(:shopline_customer_id, :updated_at, :meals_per_day)
                                    .to_h { |id, at, n| [id, { at: at, meals: n }] }
  end

  # 記一筆跟進（狀況、客人怎麼回、下一步、下次跟進日期），存完回到原本的分頁
  def follow_up
    customer = ShoplineCustomer.find(params[:customer_id])
    fu = CrownFollowUp.new(follow_up_params.merge(shopline_customer: customer, user: current_user))
    fu.next_follow_up_on = nil if fu.ordered? && params.dig(:crown_follow_up, :next_follow_up_on).blank?
    back = crown_members_path(params.permit(:view, :level, :page).to_h.compact_blank)
    if fu.save
      redirect_to back, notice: "已記錄 #{customer.full_name.presence || '客人'} 的跟進#{fu.next_follow_up_on ? "，下次 #{fu.next_follow_up_on.strftime('%-m/%-d')}" : ''}"
    else
      redirect_to "#{back}#crown-#{customer.id}", alert: "沒有存到：#{fu.errors.full_messages.join('、')}"
    end
  end

  private

  def follow_up_params
    params.require(:crown_follow_up).permit(:situation, :reply, :next_step, :next_follow_up_on)
  end

  # 今天要跟進：最新一筆紀錄的下次跟進日已到；或從沒跟進過、本月沒達標就會掉級的人
  # 今天已處理：今天有人記過跟進或回訪紀錄、而且已經不在今天清單上的皇冠會員
  def done_today_count(today_queue)
    since = @today.in_time_zone(TZ).beginning_of_day
    touched = CrownMember.current.where(shopline_customer_id: CrownFollowUp.where("created_at >= ?", since).select(:shopline_customer_id))
                         .or(CrownMember.current.where(shopline_customer_id: EatingFollowUp.where("created_at >= ?", since).select(:shopline_customer_id)))
    touched.where.not(id: today_queue.select(:id)).count
  end

  def follow_up_queue(urgent)
    due_ids = CrownFollowUp.latest_per_customer.where("next_follow_up_on <= ?", @today).select(:shopline_customer_id)
    # 吃法表回訪紀錄（按品項）排的下次回訪日到了，也要出現在今天要跟進
    eating_due = EatingFollowUp.latest_per_product.where("next_on <= ?", @today).select(:shopline_customer_id)
    CrownMember.current.where(shopline_customer_id: due_ids)
               .or(CrownMember.current.where(shopline_customer_id: eating_due))
               .or(CrownMember.current.where(id: urgent.select(:id))
                              .where.not(shopline_customer_id: CrownFollowUp.select(:shopline_customer_id)))
  end

  # { customer_id => { 月初日期 => 金額 } }（已付款，同一張訂單取 MAX(total_amount)，台灣時間月份）
  def monthly_spend(ids, months)
    return {} if ids.empty?

    sql = <<~SQL
      WITH o AS (
        SELECT shopline_customer_id cid, order_number, MIN(order_date) d, MAX(total_amount) amt
        FROM shopline_orders
        WHERE payment_status = '已付款' AND shopline_customer_id IN (:ids)
          AND order_number IS NOT NULL AND order_number <> '' AND order_date >= :from
        GROUP BY 1, 2
      )
      SELECT cid, date_trunc('month', d AT TIME ZONE 'UTC' AT TIME ZONE :tz)::date m, SUM(amt) FROM o GROUP BY 1, 2
    SQL
    rows = ActiveRecord::Base.connection.select_rows(
      ActiveRecord::Base.sanitize_sql([sql, { ids: ids, from: months.min.in_time_zone(TZ).beginning_of_day, tz: TZ }])
    )
    rows.each_with_object(Hash.new { |h, k| h[k] = {} }) { |(cid, m, amt), h| h[cid.to_i][Date.parse(m.to_s)] = amt.to_f }
  end

  # 最近一次已付款訂單：日期、品項、金額
  def last_orders(ids)
    return {} if ids.empty?

    sql = <<~SQL
      SELECT DISTINCT ON (cid) cid, d, amt, items FROM (
        SELECT shopline_customer_id cid, order_number, MIN(order_date) d, MAX(total_amount) amt,
               string_agg(product_name || CASE WHEN quantity > 1 THEN '×' || quantity ELSE '' END, '、' ORDER BY id) items
        FROM shopline_orders
        WHERE payment_status = '已付款' AND shopline_customer_id IN (:ids) AND order_number IS NOT NULL AND order_number <> ''
        GROUP BY 1, 2
      ) x ORDER BY cid, d DESC
    SQL
    ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql([sql, { ids: ids }])).to_h do |cid, d, amt, items|
      [cid.to_i, { date: Time.find_zone("UTC").parse(d.to_s).in_time_zone(TZ).to_date, amount: amt.to_f, items: items.to_s }]
    end
  end
end

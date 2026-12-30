# frozen_string_literal: true

# 皇冠會員專區：💎 鑽石／👑 黃金皇冠、本月未達標、已取消的歷史紀錄（規則見 CrownMember，CrownMemberSync 每次匯入訂單後重算）
class CrownMembersController < ApplicationController
  PER_PAGE = 50
  WAIT_PER_PAGE = 20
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

    q = CrownTodayQueue.new(@today)
    urgent = q.urgent
    today_queue = q.queue
    tiers = CrownMember.group(:tier).count
    @done_today = q.done_count
    @counts = { "today" => today_queue.count, "diamond" => tiers["diamond"].to_i, "gold" => tiers["gold"].to_i,
                "urgent" => urgent.count, "lapsed" => tiers[nil].to_i }

    scope = case @view
            when "today"   then today_queue
            when "urgent"  then urgent
            when "lapsed"  then CrownMember.lapsed
            else CrownMember.where(tier: @view)
            end
    # 從「等客人回覆」表點進來：只看這一位，方便她回了直接改狀況
    @cid = params[:cid].to_i
    scope = scope.where(shopline_customer_id: @cid) if @cid.positive?
    if @view == "today"
      @waiting = CrownFollowUp.waiting_reply(@today)
      @wf = %w[action replied due first second all].include?(params[:wf]) ? params[:wf] : "action"
      rows = @waiting[:rows].select do |r|
        case @wf
        when "replied" then r[:replied]
        when "due" then r[:due]
        when "first" then !r[:second]
        when "second" then r[:second]
        when "all" then true
        else r[:replied] || r[:due] || !r[:second]
        end
      end
      @waiting_pages = [(rows.size / WAIT_PER_PAGE.to_f).ceil, 1].max
      @wpage = params[:wpage].to_i.clamp(1, @waiting_pages)
      @waiting_shown = rows.size
      @waiting_rows = rows.slice((@wpage - 1) * WAIT_PER_PAGE, WAIT_PER_PAGE) || []
      @waiting_tiers = CrownMember.current.where(shopline_customer_id: @waiting[:rows].map { |r| r[:follow_up].shopline_customer_id })
                                  .pluck(:shopline_customer_id, :tier).to_h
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
    @aespa_notes = MuseCustomerNote.for_customers(ids)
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

  # 已跟進紀錄：某一天（預設今天）記過的皇冠跟進＋吃法表回訪紀錄，一筆一列的表格，最近記的在前
  def log
    @today = Time.current.in_time_zone(TZ).to_date
    @date = (Date.iso8601(params[:date].to_s) rescue nil) || @today
    @date = @today if @date > @today
    range = @date.in_time_zone(TZ).all_day
    fus = CrownFollowUp.where(created_at: range).includes(:user).to_a
    eats = EatingFollowUp.where(created_at: range).includes(:user).to_a
    @tiers = CrownMember.where(shopline_customer_id: (fus + eats).map(&:shopline_customer_id).uniq)
                        .pluck(:shopline_customer_id, :tier).to_h
    eats.select! { |e| @tiers.key?(e.shopline_customer_id) }
    records = (fus + eats).sort_by { |r| -r.created_at.to_f }
    @situations = fus.group_by(&:shopline_customer_id).transform_values { |r| r.max_by(&:created_at).situation }.values.tally
    @people = records.map(&:shopline_customer_id).uniq.size
    @customers = ShoplineCustomer.where(id: records.map(&:shopline_customer_id).uniq).index_by(&:id)

    @total = records.size
    @total_pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @total_pages)
    @records = records.slice((@page - 1) * PER_PAGE, PER_PAGE) || []
    @days = CrownFollowUp.where(created_at: (@today - 13).in_time_zone(TZ).beginning_of_day..)
                         .group(Arel.sql("(created_at AT TIME ZONE 'UTC' AT TIME ZONE '#{TZ}')::date"))
                         .distinct.count(:shopline_customer_id)
                         .transform_keys { |d| d.is_a?(Date) ? d : Date.parse(d.to_s) }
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

  # 勾／取消「IG 聯絡不到，改用官方 LINE」（記在客人資料上，其他頁也看得到），存完回到同一位客人
  def line_contact
    customer = ShoplineCustomer.find(params[:customer_id])
    profile = customer.customer_profile || customer.build_customer_profile
    on = params[:contact_via_line] == "1"
    profile.update!(contact_via_line: on)
    back = crown_members_path(params.permit(:view, :level, :page).to_h.compact_blank)
    redirect_to "#{back}#crown-#{customer.id}",
                notice: "#{customer.full_name.presence || '客人'}：#{on ? '已改用官方 LINE 聯絡' : '已取消官方 LINE 聯絡'}"
  end

  # 試算「一個月滿 $40,000 也算黃金」：會多出哪些人（只算，不改資料；鑽石那條已是正式規則）
  def rule_preview
    @today = Time.current.in_time_zone(TZ).to_date
    rows = CrownMemberSync.new(@today, gold_single_month: true).build_rows
    now = CrownMember.pluck(:shopline_customer_id, :tier).to_h
    @changes = rows.filter_map do |cid, r|
      next if r[:tier].nil? || r[:tier] == now[cid]
      next if now[cid] == "diamond"

      [cid, now[cid], r[:tier]]
    end
    customers = ShoplineCustomer.where(id: @changes.map(&:first)).index_by(&:id)
    @big = big_months(@changes.map(&:first))
    @changes = @changes.map { |cid, from, to| { c: customers[cid], from: from, to: to, big: @big[cid] || [] } }
                       .sort_by { |h| [h[:to] == "diamond" ? 0 : 1, -(h[:big].map(&:last).max || 0)] }
    @new_diamond = @changes.count { |h| h[:to] == "diamond" && h[:from].nil? }
    @new_gold = @changes.count { |h| h[:to] == "gold" && h[:from].nil? }
    @upgraded = @changes.count { |h| h[:from] == "gold" }
  end

  private

  # 已跟進紀錄一筆的表格欄位
  def self.log_row(r, customer, tier)
    base = { at: r.created_at.in_time_zone(TZ), name: customer&.full_name.presence || "（沒有姓名）",
             tier: CrownMember.tier_name(tier) || "已取消", level: customer&.membership_level.presence || "一般會員",
             user: r.user&.username.to_s }
    if r.is_a?(CrownFollowUp)
      base.merge(kind: "皇冠跟進", situation: r.situation_label.to_s, reply: r.reply.to_s, next_step: r.next_step.to_s,
                 next_on: r.next_follow_up_on)
    else
      reply = [r.usage_note.presence, (r.gift_note.present? ? "贈品：#{r.gift_note}" : nil)].compact.join("／")
      base.merge(kind: "吃法表回訪・#{r.label || r.product_key}", situation: r.restock_label.to_s, reply: reply,
                 next_step: r.next_step.to_s, next_on: r.next_on)
    end
  end

  # { customer_id => [[月份, 金額]…] }：單月消費滿 $40,000 的月份（最近 4 個月）
  def big_months(ids)
    return {} if ids.empty?

    sql = <<~SQL
      WITH o AS (
        SELECT shopline_customer_id cid, order_number, MIN(order_date) d, MAX(total_amount) amt
        FROM shopline_orders
        WHERE payment_status = '已付款' AND shopline_customer_id IN (:ids) AND order_number IS NOT NULL AND order_number <> ''
        GROUP BY 1, 2
      )
      SELECT cid, to_char(date_trunc('month', d AT TIME ZONE 'UTC' AT TIME ZONE :tz), 'YYYY-MM') m, SUM(amt) FROM o
      GROUP BY 1, 2 HAVING SUM(amt) >= :big ORDER BY 2
    SQL
    rows = ActiveRecord::Base.connection.select_rows(
      ActiveRecord::Base.sanitize_sql([sql, { ids: ids, tz: TZ, big: CrownMember::GOLD_THRESHOLD * 2 }])
    )
    rows.each_with_object(Hash.new { |h, k| h[k] = [] }) { |(cid, m, amt), h| h[cid.to_i] << [m, amt.to_f] }
  end

  def follow_up_params
    params.require(:crown_follow_up).permit(:situation, :reply, :next_step, :next_follow_up_on)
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

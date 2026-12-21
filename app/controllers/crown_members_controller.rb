# frozen_string_literal: true

# 皇冠會員專區：💎 鑽石／👑 黃金皇冠、本月未達標、已取消的歷史紀錄（規則見 CrownMember，CrownMemberSync 每次匯入訂單後重算）
class CrownMembersController < ApplicationController
  PER_PAGE = 50
  TZ = "Asia/Taipei"
  RECENT_MONTHS = 4
  VIEWS = {
    "diamond" => "💎 鑽石皇冠",
    "gold"    => "👑 黃金皇冠",
    "pending" => "本月還沒達標",
    "lapsed"  => "已取消（歷史紀錄）"
  }.freeze

  def index
    @today = Time.current.in_time_zone(TZ).to_date
    @current = @today.beginning_of_month
    @view = VIEWS.key?(params[:view]) ? params[:view] : "diamond"
    @level = params[:level].to_s.strip

    current = CrownMember.current.to_a
    current_spend = monthly_spend(current.map(&:shopline_customer_id), [@current])
    pending_ids = current.reject { |m| current_spend.dig(m.shopline_customer_id, @current).to_f >= m.threshold }.map(&:shopline_customer_id)

    tiers = CrownMember.group(:tier).count
    @counts = { "diamond" => tiers["diamond"].to_i, "gold" => tiers["gold"].to_i, "pending" => pending_ids.size, "lapsed" => tiers[nil].to_i }

    scope = case @view
            when "pending" then CrownMember.where(shopline_customer_id: pending_ids)
            when "lapsed"  then CrownMember.lapsed
            else CrownMember.where(tier: @view)
            end
    @levels = scope.joins(:shopline_customer).group("COALESCE(NULLIF(shopline_customers.membership_level, ''), '一般會員')").count
    if @level.present?
      scope = scope.joins(:shopline_customer)
      scope = @level == "一般會員" ? scope.where(shopline_customers: { membership_level: [nil, "", "一般會員"] }) : scope.where(shopline_customers: { membership_level: @level })
    end
    scope = @view == "lapsed" ? scope.order(gold_last_month: :desc, gold_longest: :desc) : scope.order(Arel.sql("tier = 'diamond' DESC"), streak: :desc, gold_longest: :desc)

    @total = scope.count
    @total_pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @total_pages)
    @members = scope.includes(:shopline_customer).offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a

    ids = @members.map(&:shopline_customer_id)
    @month_keys = (0...RECENT_MONTHS).map { |i| @current << (RECENT_MONTHS - 1 - i) }
    @spend = monthly_spend(ids, @month_keys)
    @last_orders = last_orders(ids)
    @crown_gifts = PrGift.where(shopline_customer_id: ids, kind: PrGift::CROWN_KIND).recent_first.group_by(&:shopline_customer_id)
  end

  private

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

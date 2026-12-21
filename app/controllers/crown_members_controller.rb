# frozen_string_literal: true

# 皇冠會員專區：連續 2 個月以上、每月消費滿 $20,000 的客人（規則見 CrownMember，名單由 CrownMemberSync 每次匯入訂單後重算）
class CrownMembersController < ApplicationController
  PER_PAGE = 50
  TZ = "Asia/Taipei"
  RECENT_MONTHS = 4
  VIEWS = {
    "all"     => "全部",
    "streak2" => "連續 2 個月",
    "streak3" => "連續 3 個月以上",
    "pending" => "本月還沒達標"
  }.freeze

  def index
    @today = Time.current.in_time_zone(TZ).to_date
    @current = @today.beginning_of_month
    @view = VIEWS.key?(params[:view]) ? params[:view] : "all"
    @level = params[:level].to_s.strip

    all = CrownMember.includes(:shopline_customer)
    @month_keys = (0...RECENT_MONTHS).map { |i| @current << (RECENT_MONTHS - 1 - i) }
    current_spend = monthly_spend(all.map(&:shopline_customer_id), [@current])
    pending_ids = all.reject { |m| current_spend.dig(m.shopline_customer_id, @current).to_f >= CrownMember::THRESHOLD }.map(&:shopline_customer_id)

    @counts = {
      "all"     => all.size,
      "streak2" => all.count { |m| m.streak == 2 },
      "streak3" => all.count { |m| m.streak >= 3 },
      "pending" => pending_ids.size
    }
    @levels = all.map { |m| m.shopline_customer&.membership_level.presence || "一般會員" }.tally

    scope = case @view
            when "streak2" then all.where(streak: 2)
            when "streak3" then all.where("streak >= 3")
            when "pending" then all.where(shopline_customer_id: pending_ids)
            else all
            end
    if @level.present?
      scope = scope.joins(:shopline_customer)
      scope = @level == "一般會員" ? scope.where(shopline_customers: { membership_level: [nil, "", "一般會員"] }) : scope.where(shopline_customers: { membership_level: @level })
    end
    scope = scope.order(streak: :desc, chain_amount: :desc)

    @total = scope.count
    @total_pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @total_pages)
    @members = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a

    ids = @members.map(&:shopline_customer_id)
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

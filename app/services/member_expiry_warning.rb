# frozen_string_literal: true

# 卡別到期預警名單：卡別到期日在今天到 N 天內的有卡會員，這一期累積消費、還差多少才能續卡、平常買什麼。
#
# 口徑：
#   - 續卡門檻依 Shopline 後台會員分級（12 個月內購物滿）：白卡 5 萬／銀卡 10 萬／金卡 20 萬／黑卡 30 萬
#   - 這一期＝到期日前 365 天到今天；只算已付款，整單金額同每月營運報表
#   - 這是 CRM 估算：12/31 抽查 3 人，1 人跟 Shopline 後台「會籍內累積消費」一樣，2 人 Shopline 少算了最近一張訂單，
#     所以頁面每列附 Shopline 後台連結，聯絡前以後台為準
#   - 平常買什麼＝近 365 天買最多（瓶數）的 3 個產品
#   - 排除：黑名單／負向標籤（含同 IG 帳號）、CRM 標記整個客人已流失、買過「肉鹼1代謝錠1薑黃1清纖粉1」組合；
#     排除的人數和姓名列在頁面上
class MemberExpiryWarning
  RENEWAL = MemberSegments::RENEWAL
  CARNITINE_COMBO = "肉鹼1代謝錠1薑黃1清纖粉1"

  Row = Struct.new(:customer_id, :shopline_id, :name, :ig, :level, :expiry, :days_left, :spent, :gap, :last_order, :products, keyword_init: true) do
    def reached? = gap <= 0
  end

  def initialize(today: Date.current, window: MemberSegments::EXPIRY_WINDOW)
    @today = today
    @window = window
  end

  attr_reader :today, :window

  def rows
    build unless @rows
    @rows
  end

  def excluded
    build unless @excluded
    @excluded
  end

  private

  def build
    cands = ShoplineCustomer.where.not(shopline_id: nil)
                            .where(membership_level: RENEWAL.keys)
                            .where(membership_expiry_date: today..(today + window))
                            .where.not(email: [nil, ""])
                            .order(updated_at: :desc)
                            .pluck(:id, Arel.sql("LOWER(TRIM(email))"), :full_name, :instagram_account, :membership_level, :membership_expiry_date, :shopline_id)
                            .uniq { |r| r[1] }
    ems = cands.map { |r| r[1] }

    blocked = MessageListBuilder.blacklisted_emails
    churned = MessageListBuilder.churned_emails(nil).select { |_, label| label.to_s.end_with?("：全部") } # 只排整個客人流失
    combo   = ShoplineOrder.where(payment_status: "已付款").where("product_name ILIKE ?", "%#{CARNITINE_COMBO}%")
                           .where("LOWER(TRIM(email)) IN (?)", ems.presence || [""])
                           .distinct.pluck(Arel.sql("LOWER(TRIM(email))")).to_set

    @excluded = { "黑名單／負向標籤" => [], "已流失" => [], "買過肉鹼組合" => [] }
    keep = cands.select do |(_, em, name)|
      reason = if blocked.key?(em) then "黑名單／負向標籤"
               elsif churned.key?(em) then "已流失"
               elsif combo.include?(em) then "買過肉鹼組合"
               end
      @excluded[reason] << (name.presence || em) if reason
      reason.nil?
    end

    orders = order_stats(keep.map { |r| r[1] })
    @rows = keep.map do |(id, em, name, ig, lv, exp, sid)|
      o = orders[em] || {}
      spent = o.fetch(:by_day, []).sum { |d, amt| d > exp - 365 ? amt : 0 }.round
      Row.new(customer_id: id, shopline_id: sid, name: name.presence || em, ig: ig.to_s.strip.delete_prefix("@").presence, level: lv,
              expiry: exp, days_left: (exp - today).to_i, spent: spent, gap: RENEWAL[lv] - spent,
              last_order: o[:last], products: o[:products] || [])
    end
    @rows.sort_by! { |r| [r.reached? ? 1 : 0, r.gap, r.days_left] }
  end

  def order_stats(ems)
    return {} if ems.empty?
    per_order = ActiveRecord::Base.connection.select_rows(ShoplineOrder.sanitize_sql_array([<<~SQL, ems]))
      SELECT lower(trim(email)), order_number, MAX(order_date)::date,
             CASE WHEN MAX(total_amount) > 0 THEN MAX(total_amount) ELSE SUM(COALESCE(checkout_amount, 0)) END
      FROM shopline_orders
      WHERE payment_status = '已付款' AND lower(trim(email)) IN (?)
      GROUP BY 1, 2
    SQL
    lines = ShoplineOrder.where(payment_status: "已付款").where("LOWER(TRIM(email)) IN (?)", ems)
                         .where("order_date >= ?", today - 365)
                         .pluck(Arel.sql("LOWER(TRIM(email))"), :product_name, :quantity)
    by_product = Hash.new { |h, k| h[k] = Hash.new(0) }
    lines.each do |em, pn, qty|
      fam = product_family(pn)
      by_product[em][fam] += qty.to_i.nonzero? || 1 if fam
    end
    per_order.group_by(&:first).to_h do |em, rs|
      [em, { by_day: rs.map { |_, _, d, a| [d.to_date, a.to_f] }, last: rs.map { |r| r[2].to_date }.max,
             products: by_product[em].sort_by { |_, v| -v }.first(3).map(&:first) }]
    end
  end

  # 「預購-全能6送1」→「全能」；組合品（多個產品）取第一個
  def product_family(name)
    n = name.to_s.sub(/\A(預購|員購賣場|Juby專屬開團)-/, "").strip
    n = n[/\A[^\d（(]+/].to_s.strip
    n.presence
  end
end

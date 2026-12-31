# frozen_string_literal: true

# 新客第二單名單：首購後第 20–40 天、還沒有第二單的新客，照首購產品分，附建議第二單產品。
#
# 口徑：
#   - 新客／首購／第二單用 customer_purchase_summaries（每天匯入訂單後重算，同一人跨 email 已合併）
#   - 建議第二單＝近一年首購同產品、而且有回來買的新客，第二單買什麼（前 3 名，比例）
#   - 回購率＝近一年首購同產品的新客，首購後 30／60／90 天內有第二單的比例（觀察期不滿的不算）
#   - 排除：ContactExclusions（黑名單／負向標籤、整個客人已流失、買過肉鹼組合）
class SecondOrderList
  FROM_DAY = 20
  TO_DAY   = 40

  Row = Struct.new(:customer_id, :shopline_id, :name, :ig, :level, :series, :product, :preorder, :bottles,
                   :first_date, :days, :amount, keyword_init: true)

  def initialize(today: Date.current)
    @today = today
  end

  attr_reader :today

  def rows
    build unless @rows
    @rows
  end

  def excluded
    build unless @excluded
    @excluded
  end

  # { 首購系列 => { n30:, r30:, n60:, ..., gap_median:, next: [[系列, 比例%], ...] } }
  def stats
    @stats ||= begin
      since = today - 365
      base = CustomerPurchaseSummary.where(first_date: since.beginning_of_day..)
      out = Hash.new { |h, k| h[k] = {} }
      [30, 60, 90].each do |w|
        base.where("first_date < ?", (today - w).beginning_of_day)
            .group(:first_series)
            .pluck(:first_series, Arel.sql("COUNT(*)"),
                   Arel.sql("COUNT(*) FILTER (WHERE second_date IS NOT NULL AND second_date < first_date + interval '#{w} day')"))
            .each { |s, n, r| out[s][:"n#{w}"] = n; out[s][:"r#{w}"] = r }
      end
      base.where.not(second_date: nil)
          .group(:first_series)
          .pluck(:first_series, Arel.sql("percentile_cont(0.5) WITHIN GROUP (ORDER BY EXTRACT(DAY FROM second_date - first_date))"))
          .each { |s, med| out[s][:gap_median] = med.to_f.round }
      mix = base.where.not(second_date: nil).where.not(second_series: [nil, ""])
                .group(:first_series, :second_series).count
      mix.group_by { |(f, _), _| f }.each do |f, pairs|
        total = pairs.sum { |_, c| c }
        out[f][:next] = pairs.sort_by { |_, c| -c }.first(3).map { |(_, s), c| [s, (c * 100.0 / total).round] }
        out[f][:next_n] = total
      end
      out.to_h { |k, v| [k, v] } # 去掉 default proc，才能放進快取
    end
  end

  private

  def build
    cps = CustomerPurchaseSummary.where(second_date: nil)
                                 .where(first_date: (today - TO_DAY).beginning_of_day..(today - FROM_DAY).end_of_day)
                                 .where.not(email: [nil, ""])
                                 .order(:first_date)
                                 .to_a
    ems = cps.map { |c| c.email.to_s.strip.downcase }.uniq
    customers = ShoplineCustomer.where("LOWER(TRIM(email)) IN (?)", ems.presence || [""])
                                .pluck(Arel.sql("LOWER(TRIM(email))"), :id, :shopline_id, :full_name, :instagram_account, :membership_level)
                                .to_h { |em, *rest| [em, rest] }
    items = cps.uniq { |c| c.email.to_s.strip.downcase }.map do |c|
      em = c.email.to_s.strip.downcase
      id, sid, name, ig, lv = customers[em]
      first = c.first_date.to_date
      [em, Row.new(customer_id: id, shopline_id: sid, name: name.presence || em, ig: ig.to_s.strip.delete_prefix("@").presence,
                   level: lv.presence || "一般會員", series: c.first_series.presence || "其他",
                   product: c.first_product.to_s.sub(/\A預購-/, ""), preorder: c.first_product.to_s.start_with?("預購"),
                   bottles: c.first_bottles, first_date: first, days: (today - first).to_i, amount: c.first_amount.to_f.round)]
    end
    keep, @excluded = ContactExclusions.split(items, em_of: ->(x) { x[0] }, name_of: ->(x) { x[1].name })
    @rows = keep.map(&:last).sort_by { |r| [-r.days, r.name.to_s] }
  end
end

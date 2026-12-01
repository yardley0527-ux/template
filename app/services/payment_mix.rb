# frozen_string_literal: true

# 每月付款方式排行（營運月報原本從 Shopline 截圖的那張），CRM 版多了：
#   - 跟上個月、去年同月比，佔比差幾個百分點
#   - 一次付清 vs 分期（信用卡分期＋中租）合計，以及近 12 個月分期佔比走勢
#   - 斷單警示：主要付款方式當月連續 7 天以上 0 單（2026/9/2–9/22 LINE Pay 三週 0 單就是這樣才被發現）
# 口徑：已付款、一張單一筆（同 MonthlyReport）。pluck 的聚合欄位一定要取別名，不然兩個 MAX() 同名會被當成同一型別轉成數字。退款 CRM 沒有完整資料，不列。
# 名稱整理：「銀行轉帳」2026/7/17 改名「銀行轉帳／ATM」→ 合併；中租 2025/10 前沒有標期數；
# 2026/6/2 匯入有幾張單付款方式欄位錯位成日期 → 歸「其他」。
class PaymentMix
  Row = Struct.new(:name, :amount, :orders, :share, :count_share, :prev_share, :last_year_share, keyword_init: true) do
    def avg = orders.positive? ? amount / orders : 0
    def vs_prev = prev_share && (share - prev_share)
    def vs_last_year = last_year_share && (share - last_year_share)
  end

  INSTALLMENT = /分期/
  GAP_ALERT_DAYS = 7
  GAP_MIN_ORDERS = 20 # 當月至少這麼多單的付款方式才看斷單

  def self.normalize(raw)
    name = raw.to_s.strip
    case name
    when /銀行轉帳/ then "銀行轉帳／ATM"
    when /\A中租.*\((\d+)期\)/ then "中租零卡分期（#{Regexp.last_match(1)}期）"
    when /\A中租/ then "中租零卡分期（未標期數）"
    when "", /\A\d{4}-\d{2}-\d{2}\z/ then "其他"
    else name
    end
  end

  def self.installment?(name) = name.match?(INSTALLMENT)

  def initialize(month)
    @month = month.to_date.beginning_of_month
  end

  attr_reader :month

  def rows
    @rows ||= begin
      cur = totals(@month)
      prev = shares(totals(@month.prev_month))
      last_year = shares(totals(@month.prev_year))
      amount = cur.values.sum { |v| v[:amount] }
      count = cur.values.sum { |v| v[:orders] }
      cur.map do |name, v|
        share = amount.positive? ? v[:amount] * 100.0 / amount : 0
        Row.new(name: name, amount: v[:amount], orders: v[:orders], share: share,
                count_share: count.positive? ? v[:orders] * 100.0 / count : 0,
                prev_share: prev.any? ? prev.fetch(name, 0.0) : nil,
                last_year_share: last_year.any? ? last_year.fetch(name, 0.0) : nil)
      end.sort_by { |r| -r.amount }
    end
  end

  def total_amount = rows.sum(&:amount)
  def total_orders = rows.sum(&:orders)

  # 一次付清 / 分期 / 中租 佔營收比例
  def split
    split_of(rows.to_h { |r| [r.name, { amount: r.amount }] })
  end

  # 近 12 個月（含本月）分期佔比走勢
  def trend
    (0..11).map { |i| @month.months_ago(11 - i) }.map { |m| [m, split_of(totals(m))] }
  end

  # 主要付款方式當月最長連續 0 單天數（≥ GAP_ALERT_DAYS 才回傳）
  def gaps
    last_day = [@month.end_of_month, Date.current - 1].min
    return [] if last_day < @month

    days_by_method.filter_map do |name, days|
      next if days.size < GAP_MIN_ORDERS

      longest = longest_gap(days.uniq.sort, @month, last_day)
      { name: name, days: longest[:days], from: longest[:from], to: longest[:to] } if longest[:days] >= GAP_ALERT_DAYS
    end
  end

  private

  def split_of(by_name)
    total = by_name.values.sum { |v| v[:amount] }
    return { installment: nil, zhongzu: nil, card_installment: nil } unless total.positive?

    pick = ->(&cond) { by_name.select { |n, _| cond.call(n) }.values.sum { |v| v[:amount] } * 100.0 / total }
    { installment: pick.call { |n| self.class.installment?(n) },
      zhongzu: pick.call { |n| n.start_with?("中租") },
      card_installment: pick.call { |n| n == "信用卡分期付款" } }
  end

  def shares(by_name)
    total = by_name.values.sum { |v| v[:amount] }
    total.positive? ? by_name.transform_values { |v| v[:amount] * 100.0 / total } : {}
  end

  # { 付款方式 => { amount:, orders: } }
  def totals(month)
    @totals ||= {}
    @totals[month] ||= orders_in(month).each_with_object(Hash.new { |h, k| h[k] = { amount: 0.0, orders: 0 } }) do |o, h|
      h[o[:method]][:amount] += o[:amount]
      h[o[:method]][:orders] += 1
    end
  end

  def days_by_method
    orders_in(@month).group_by { |o| o[:method] }.transform_values { |os| os.map { |o| o[:date] } }
  end

  def orders_in(month)
    @orders ||= {}
    @orders[month] ||= ShoplineOrder.where(payment_status: "已付款")
                                    .where("order_date::date BETWEEN ? AND ?", month, month.end_of_month)
                                    .group(:order_number)
                                    .pluck(Arel.sql("MAX(payment_method) AS pay"), Arel.sql("MIN(order_date::date) AS day"),
                                           Arel.sql("MAX(total_amount) AS total"), Arel.sql("SUM(COALESCE(checkout_amount, 0)) AS checkout"))
                                    .map do |method, date, total, checkout|
                                      { method: self.class.normalize(method), date: date.to_date,
                                        amount: total.to_f.positive? ? total.to_f : checkout.to_f }
                                    end
  end

  def longest_gap(days, from, to)
    best = { days: 0, from: nil, to: nil }
    edges = [from - 1] + days + [to + 1]
    edges.each_cons(2) do |a, b|
      gap = (b - a).to_i - 1
      best = { days: gap, from: a + 1, to: b - 1 } if gap > best[:days]
    end
    best
  end
end

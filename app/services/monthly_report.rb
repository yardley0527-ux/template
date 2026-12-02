# frozen_string_literal: true

# 每月營運報表（取代營運每月月初手做的兩張表），一年一份：
#   表一：總營業額、總訂單量、總消費顧客數、平均訂單金額、回購率、新增會員數
#   表二：新客／舊客人數、消費額、平均消費、新舊比例、新客當月回購
# 口徑（同銷售日報／OrderBrief::DailyTotals）：
#   - 只算已付款；整單金額取 total_amount 最大值，整張單都空白就用各行 checkout_amount 加總
#   - 一個人＝email，同 IG 的分身 email 算同一人
#   - 新客＝這個月第一次付款（看全部歷史）；新客回購＝當月新客同月又下第二張以後的單，金額是第二張起的合計
#   - 回購率＝到這個月底的近 365 天有買的人裡，買 2 張以上的比例（對過 2026 年營運表，差 0–2 個百分點）
#   - 新增會員數＝shopline_customers.member_registered_at 在這個月
# Shopline 後台的「成交總額／成交訂單總量」CRM 算不出來，不放（2026-12-01 使用者決定）。
class MonthlyReport
  Month = Struct.new(:month, :revenue, :orders, :customers, :repeat_rate, :new_members,
                     :new_customers, :new_amount, :old_customers, :old_amount,
                     :new_repeat_customers, :new_repeat_amount, keyword_init: true) do
    # 營運原本的表「平均訂單金額」是營業額 ÷ 消費顧客數（不是 ÷ 訂單數），照原表算
    def avg_order = customers.positive? ? revenue / customers : 0
    def new_avg = new_customers.positive? ? new_amount / new_customers : 0
    def old_avg = old_customers.positive? ? old_amount / old_customers : 0
    def new_old_ratio = old_customers.positive? ? (new_customers.to_f / old_customers).round(2) : nil
  end

  FIRST_YEAR = 2024
  IG_JUNK = OrderBrief::Report::IG_JUNK

  def self.years(today = Date.current) = (FIRST_YEAR..today.year).to_a.reverse

  def self.cached(year)
    key = ["monthly_report/v1", year, ShoplineOrder.maximum(:updated_at)&.to_i, ShoplineCustomer.maximum(:updated_at)&.to_i]
    Rails.cache.fetch(key, expires_in: 12.hours) { new(year).months }
  end

  def initialize(year, today: Date.current)
    @year = year.to_i
    @today = today
  end

  def data_through
    ShoplineOrder.where(payment_status: "已付款").maximum(Arel.sql("order_date::date"))&.to_date
  end

  def months
    last = @year == @today.year ? @today.month : 12
    (1..last).map { |m| build(Date.new(@year, m, 1)) }.reject { |m| m.orders.zero? }
  end

  private

  def build(month)
    month_end = month.end_of_month
    rows = orders.select { |o| o[:date] >= month && o[:date] <= month_end }
    by_person = rows.group_by { |o| o[:person] }

    new_people = by_person.select { |person, _| (d = first_paid[person]) && d >= month }
    old_people = by_person.reject { |person, _| new_people.key?(person) }
    repeaters = new_people.values.select { |os| os.size > 1 }

    Month.new(
      month: month,
      revenue: rows.sum { |o| o[:amount] },
      orders: rows.size,
      customers: by_person.size,
      repeat_rate: repeat_rate(month_end),
      new_members: new_members[month] || 0,
      new_customers: new_people.size,
      new_amount: new_people.values.flatten.sum { |o| o[:amount] },
      old_customers: old_people.size,
      old_amount: old_people.values.flatten.sum { |o| o[:amount] },
      new_repeat_customers: repeaters.size,
      new_repeat_amount: repeaters.sum { |os| os.sort_by { |o| [o[:date], o[:number]] }.drop(1).sum { |o| o[:amount] } }
    )
  end

  def repeat_rate(month_end)
    from = month_end - 364
    counts = orders.select { |o| o[:date] >= from && o[:date] <= month_end }.group_by { |o| o[:person] }.transform_values(&:size)
    return nil if counts.empty?

    (counts.count { |_, n| n >= 2 } * 100.0 / counts.size).round
  end

  # 今年＋前一年（算回購率要往前 365 天）的已付款訂單，一張單一筆
  def orders
    @orders ||= ShoplineOrder.where(payment_status: "已付款")
                             .where("order_date::date BETWEEN ? AND ?", Date.new(@year - 1, 1, 1), Date.new(@year, 12, 31))
                             .where.not(email: [nil, ""])
                             .group(Arel.sql("lower(trim(email))"), :order_number)
                             .pluck(Arel.sql("lower(trim(email))"), :order_number, Arel.sql("MIN(order_date::date)"),
                                    Arel.sql("MAX(total_amount)"), Arel.sql("SUM(COALESCE(checkout_amount, 0))"))
                             .map do |email, number, date, total, checkout|
                               { person: person_of(email), number: number, date: date.to_date,
                                 amount: total.to_f.positive? ? total.to_f : checkout.to_f }
                             end
  end

  # 每個人（含分身）第一次付款的日期，看全部歷史
  def first_paid
    @first_paid ||= ShoplineOrder.where(payment_status: "已付款").where.not(email: [nil, ""])
                                 .group(Arel.sql("lower(trim(email))")).minimum(Arel.sql("order_date::date"))
                                 .each_with_object({}) do |(email, date), h|
                                   person = person_of(email)
                                   h[person] = [h[person], date.to_date].compact.min
                                 end
  end

  def new_members
    @new_members ||= ShoplineCustomer.where(member_registered_at: Date.new(@year, 1, 1).beginning_of_day..Date.new(@year, 12, 31).end_of_day)
                                     .group(Arel.sql("date_trunc('month', member_registered_at)::date")).count
                                     .transform_keys(&:to_date)
  end

  # 同 IG 的 email 算同一人：用該 IG 底下字母序最小的 email 當代表
  def person_of(email)
    person_map[email] || email
  end

  def person_map
    @person_map ||= begin
      pairs = ShoplineCustomer.where.not(instagram_account: [nil, ""]).where.not(email: [nil, ""])
                              .pluck(Arel.sql("lower(trim(email))"), Arel.sql("lower(trim(instagram_account))"))
                              .reject { |_, ig| IG_JUNK.include?(ig) }
      by_ig = pairs.group_by(&:last).transform_values { |list| list.map(&:first).min }
      pairs.to_h { |email, ig| [email, by_ig[ig]] }
    end
  end

  # 新客月報（NewCustomerProductReport）沿用同一套「一個人」與「第一次付款」口徑
  public :first_paid, :person_of
end

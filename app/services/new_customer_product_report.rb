# frozen_string_literal: true

# 新客月報：每個月的新客裡，有多少人買了各產品。打開頁面就算到最新，不用再手動產報告。
# 口徑同每月營運報表（MonthlyReport）：
#   - 只算已付款；一個人＝email，同 IG 的分身 email 算同一人
#   - 新客＝這個月第一次付款（看全部歷史，不是「今年以前沒買過」）
#   - 某產品的新客＝這個月的新客，當月任一張單的品名含該產品（組合品項每個產品都算）
#   - 產品清單＝CrmProduct.for_analysis，一個新客同月買多個產品會在多個產品各算一次
class NewCustomerProductReport
  KEYWORDS = { "冰晶蕃茄" => %w[冰晶蕃茄 冰晶番茄], "冰晶番茄" => %w[冰晶蕃茄 冰晶番茄] }.freeze

  Result = Struct.new(:year, :months, :products, :counts, :totals, :last_year, keyword_init: true) do
    def total_for(product) = months.sum { |m| counts.dig(product, m) || 0 }
    def peak_for(product) = months.max_by { |m| counts.dig(product, m) || 0 }
    def new_total = months.sum { |m| totals[m] || 0 }
  end

  def self.years(today = Date.current) = (2025..today.year).to_a.reverse

  def self.cached(year)
    key = ["new_customer_product_report/v1", year, ShoplineOrder.maximum(:updated_at)&.to_i,
           CrmProduct.maximum(:updated_at)&.to_i]
    Rails.cache.fetch(key, expires_in: 12.hours) { new(year).result }
  end

  def initialize(year, today: Date.current)
    @year = year.to_i
    @today = today
    @base = MonthlyReport.new(@year, today: today)
  end

  def result
    last = @year == @today.year ? @today.month : 12
    months = (1..last).map { |m| Date.new(@year, m, 1) }
    this_year = count_for(months)
    # 去年同期：同樣 1 月到這個月（今年的話本月只到今天，去年也只算到同一天）
    ly_months = months.map { |m| m.prev_year }
    ly_cutoff = @year == @today.year ? @today.prev_year : nil
    last_year = count_for(ly_months, cutoff: ly_cutoff)

    Result.new(year: @year, months: months, products: products,
               counts: this_year[:counts], totals: this_year[:totals],
               last_year: products.to_h { |p| [p, ly_months.sum { |m| last_year[:counts].dig(p, m) || 0 }] }
                                  .merge(new_total: ly_months.sum { |m| last_year[:totals][m] || 0 }))
  end

  def products
    @products ||= CrmProduct.for_analysis.order(:id).pluck(:label)
  end

  private

  def count_for(months, cutoff: nil)
    from = months.first
    to = cutoff || months.last.end_of_month
    first_paid = @base.first_paid
    counts = Hash.new { |h, k| h[k] = Hash.new(0) }
    totals = Hash.new(0)
    seen = {}

    lines = ShoplineOrder.where(payment_status: "已付款")
                         .where("order_date::date BETWEEN ? AND ?", from, to)
                         .where.not(email: [nil, ""])
                         .distinct
                         .pluck(Arel.sql("lower(trim(email))"), Arel.sql("order_date::date"), :product_name)

    lines.group_by { |email, date, _| [@base.person_of(email), date.to_date.beginning_of_month] }.each do |(person, month), rows|
      first = first_paid[person]
      next unless first && first.beginning_of_month == month

      totals[month] += 1 unless seen[[person, month]]
      seen[[person, month]] = true
      names = rows.map { |r| r[2].to_s }
      products.each do |product|
        kws = KEYWORDS.fetch(product, [product])
        counts[product][month] += 1 if names.any? { |n| kws.any? { |k| n.include?(k) } }
      end
    end
    { counts: counts.transform_values { |h| h.to_h }, totals: totals.to_h }
  end
end

# frozen_string_literal: true

module IgInsights
  # 每組限動的「下單結果」：
  # - 可歸因訂單：GA4 來源對到這組（專屬連結 utm_campaign＝igs_<帳號>_<日期>），能追到第幾張就標到第幾張
  # - 發文後 24 小時商品銷售：從這組第一張發布起 24 小時（台灣時間、跨午夜照算）內買了同一個商品、但沒對到這組來源的訂單
  # 付款口徑同訂單報表：只有「已付款」算已付款；金額用整單付款總金額（只在首行），同一張訂單只算一次。
  class OrderResults
    TZ = "Asia/Taipei"
    WINDOW = 24.hours
    GA_SETTLE = 12.hours # GA4 處理延遲：觀察期結束後再等 12 小時才當作資料齊了
    PRODUCT_ALIASES = { "冰晶蕃茄" => %w[冰晶蕃茄 冰晶番茄], "穀胱甘肽" => %w[穀胱甘肽 榖胱甘肽] }.freeze

    Order = Struct.new(:number, :placed_at, :customer_id, :customer_name, :products, :payment_status, :amount, :source, keyword_init: true) do
      def paid? = payment_status == "已付款"
    end

    Result = Struct.new(:set, :tracked, :links, :attributed, :ga_only, :product_sales, :window_end, :state, :orders_until, :ga_until, keyword_init: true) do
      def paid = attributed.select(&:paid?)
      def paid_amount = paid.sum { |o| o.amount.to_i }
      def sales_paid = product_sales.select(&:paid?)
      def sales_amount = sales_paid.sum { |o| o.amount.to_i }
    end

    def self.placed_at(number)
      digits = number.to_s.delete("#")[0, 14]
      return nil unless digits&.match?(/\A\d{14}\z/)

      Time.find_zone("UTC").strptime(digits, "%Y%m%d%H%M%S").in_time_zone(TZ)
    rescue ArgumentError
      nil
    end

    # 訂單資料截至：已匯入訂單裡最晚的下單時間
    def self.orders_until
      ShoplineOrder.where("order_number LIKE '#2%'").maximum(:order_number).then { |n| placed_at(n) }
    end

    def initialize(day:, now: Time.current)
      @day = day
      @now = now
      @orders_until = self.class.orders_until
      @ga_until = OrderSourceSync.synced_at
    end

    def for(set)
      @cache ||= {}
      @cache[set.key] ||= build(set)
    end

    private

    def build(set)
      start = set.first&.posted_at
      window_end = start && start + WINDOW
      links = IgStoryLink.where(account_key: set.key, day: @day).order(:card_index).to_a
      sources = IgOrderSource.where(account_key: set.key, day: @day, level: IgOrderSource::ATTRIBUTABLE).index_by(&:order_number)
      attributed = load_orders(sources.keys).each { |o| o.source = sources[IgOrderSource.key(o.number)] }
      ga_only = sources.keys - attributed.map { |o| IgOrderSource.key(o.number) }

      sales = []
      if start && (names = product_names(set.product)).any?
        sales = product_orders(start, window_end, names).reject { |o| sources.key?(IgOrderSource.key(o.number)) }
        all_src = IgOrderSource.where(order_number: sales.map { |o| IgOrderSource.key(o.number) }).index_by(&:order_number)
        sales.each { |o| o.source = all_src[IgOrderSource.key(o.number)] }
      end

      tracked = links.any? || sources.any?
      Result.new(set: set, tracked: tracked, links: links, attributed: attributed, ga_only: ga_only, product_sales: sales,
                 window_end: window_end, orders_until: @orders_until, ga_until: @ga_until,
                 state: state(tracked, attributed, window_end))
    end

    def state(tracked, attributed, window_end)
      return :pending if window_end.nil? || @now < window_end
      return :pending if @orders_until.nil? || @orders_until < window_end
      return :untracked unless tracked
      return :pending if attributed.empty? && (@ga_until.nil? || @ga_until < window_end + GA_SETTLE)

      attributed.any? ? :attributed : :zero
    end

    def product_names(product)
      return [] if product.blank? || product.start_with?("@") || product.include?("公司")

      PRODUCT_ALIASES.fetch(product, [product])
    end

    def load_orders(keys)
      return [] if keys.empty?

      assemble(ShoplineOrder.where(order_number: keys.flat_map { |k| ["##{k}", k] }))
    end

    def product_orders(from, to, names)
      days = (from.to_date..to.to_date).to_a
      like = names.map { |n| ShoplineOrder.sanitize_sql_like(n) }
      scope = ShoplineOrder.where(order_date: days.first.beginning_of_day..days.last.end_of_day)
                           .where(like.map { "product_name ILIKE ?" }.join(" OR "), *like.map { |n| "%#{n}%" })
      numbers = scope.distinct.pluck(:order_number).select { |n| (t = self.class.placed_at(n)) && t >= from && t < to }
      assemble(ShoplineOrder.where(order_number: numbers))
    end

    def assemble(scope)
      rows = scope.to_a.group_by(&:order_number)
      rows.map do |number, lines|
        first = lines.find { |l| l.total_amount.to_f.positive? } || lines.first
        Order.new(number: number, placed_at: self.class.placed_at(number), customer_id: first.shopline_customer_id,
                  customer_name: first.customer_name,
                  products: lines.map { |l| [l.product_name, l.quantity] }.uniq,
                  payment_status: first.payment_status, amount: lines.map { |l| l.total_amount.to_f }.max)
      end.sort_by { |o| o.placed_at || Time.at(0) }
    end
  end
end

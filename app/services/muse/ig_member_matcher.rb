# Muse 送來的 IG 帳號 → 對 CRM 會員（shopline_customers.instagram_account，去掉 @ 和 instagram 網址、不分大小寫）。
# 同一個 IG 對到多位會員時取訂單最多的那位。回傳 { "ig帳號" => { customer:, orders:, last_order_on: } }
module Muse
  class IgMemberMatcher
    NORMALIZED_IG_SQL = "lower(regexp_replace(trim(shopline_customers.instagram_account), '^@|https?://(www\\.)?instagram\\.com/|/$', '', 'g'))"

    def self.call(handles)
      handles = handles.compact.uniq
      return {} if handles.empty?

      customers = ShoplineCustomer.where("#{NORMALIZED_IG_SQL} IN (:handles)", handles: handles)
                                  .select("shopline_customers.*, #{NORMALIZED_IG_SQL} AS normalized_ig").to_a
      return {} if customers.empty?

      stats = ShoplineOrder.where(shopline_customer_id: customers.map(&:id))
                           .group(:shopline_customer_id)
                           .pluck(:shopline_customer_id, Arel.sql("COUNT(DISTINCT order_number)"), Arel.sql("MAX(order_date)"))
                           .to_h { |id, n, last| [id, { orders: n, last_order_on: last&.in_time_zone("Asia/Taipei")&.to_date }] }

      customers.group_by(&:normalized_ig).transform_values do |list|
        best = list.max_by { |c| stats.dig(c.id, :orders).to_i }
        { customer: best, orders: stats.dig(best.id, :orders).to_i, last_order_on: stats.dig(best.id, :last_order_on) }
      end
    end
  end
end

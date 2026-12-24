# frozen_string_literal: true

# 破萬還沒做吃法表：區間內有單筆滿 $10,000 已付款訂單、但還沒有客製吃法表的客人。
# 每日訂單明細「破萬還沒做吃法表」分頁用；SOP 步驟三每天從這裡挑人做。
# 皇冠會員（步驟一）和黑卡、金卡（步驟二）已經在前面的步驟做，這裡不列。
class HighSpenderNoSchedule
  MIN_AMOUNT = 10_000
  SKIP_LEVELS = %w[黑卡 金卡].freeze

  Row = Struct.new(:customer, :order_number, :date, :amount, :products, :first_time, keyword_init: true)

  def self.call(start_date, end_date) = new(start_date, end_date).call

  def initialize(start_date, end_date)
    @range = start_date.beginning_of_day..end_date.end_of_day
  end

  def call
    sql = <<~SQL
      WITH o AS (
        SELECT shopline_customer_id cid, order_number, MIN(order_date) d,
               CASE WHEN MAX(NULLIF(total_amount, 0)) IS NOT NULL THEN MAX(NULLIF(total_amount, 0)) ELSE SUM(COALESCE(checkout_amount, 0)) END amt,
               STRING_AGG(DISTINCT product_name || ' ×' || quantity::text, '、') products
        FROM shopline_orders
        WHERE payment_status = '已付款' AND shopline_customer_id IS NOT NULL
          AND order_number IS NOT NULL AND order_number <> ''
          AND order_date BETWEEN :from AND :to
        GROUP BY 1, 2
      )
      SELECT DISTINCT ON (o.cid) o.*,
             NOT EXISTS (SELECT 1 FROM shopline_orders p
                         WHERE p.shopline_customer_id = o.cid AND p.payment_status = '已付款'
                           AND p.order_date < o.d AND p.order_number <> o.order_number) first_time
      FROM o
      WHERE o.amt >= :min
        AND NOT EXISTS (SELECT 1 FROM customer_eating_schedules s WHERE s.shopline_customer_id = o.cid)
        AND NOT EXISTS (SELECT 1 FROM crown_members m WHERE m.shopline_customer_id = o.cid AND m.tier IS NOT NULL)
      ORDER BY o.cid, o.amt DESC
    SQL
    rows = ShoplineOrder.connection.select_all(
      ShoplineOrder.sanitize_sql_array([sql, { from: @range.begin, to: @range.end, min: MIN_AMOUNT }])
    ).to_a
    return [] if rows.empty?

    customers = ShoplineCustomer.where(id: rows.map { |r| r["cid"] })
                                .where("membership_level IS NULL OR membership_level NOT IN (?)", SKIP_LEVELS).index_by(&:id)
    rows.filter_map do |r|
      c = customers[r["cid"]] or next
      Row.new(customer: c, order_number: r["order_number"], date: r["d"], amount: r["amt"].to_i,
              products: r["products"], first_time: ActiveModel::Type::Boolean.new.cast(r["first_time"]))
    end.sort_by { |r| [r.first_time ? 0 : 1, -r.amount] }
  end
end

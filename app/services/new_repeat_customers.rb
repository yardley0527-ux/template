# frozen_string_literal: true

# 剛開始回購的新客：區間內下了「第二張」已付款訂單、而且第一張在這張之前 60 天內的客人。
# 每日訂單明細「剛回購的新客」分頁用；SOP 步驟四每天從這裡做客製吃法表。
class NewRepeatCustomers
  WINDOW_DAYS = 60

  Row = Struct.new(:customer, :first_order, :second_order, :month_spend, :eating_schedule, keyword_init: true)
  Order = Struct.new(:number, :date, :amount, :products, keyword_init: true)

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
          AND shopline_customer_id IN (
            SELECT DISTINCT shopline_customer_id FROM shopline_orders
            WHERE payment_status = '已付款' AND order_date BETWEEN :from AND :to)
        GROUP BY 1, 2
      ), r AS (
        SELECT o.*, ROW_NUMBER() OVER (PARTITION BY cid ORDER BY d, order_number) n FROM o
      )
      SELECT s.cid, f.order_number f_no, f.d f_d, f.amt f_amt, f.products f_p,
             s.order_number s_no, s.d s_d, s.amt s_amt, s.products s_p
      FROM r s JOIN r f ON f.cid = s.cid AND f.n = 1
      WHERE s.n = 2 AND s.d BETWEEN :from AND :to AND s.d - f.d <= interval '#{WINDOW_DAYS} days'
      ORDER BY s.d DESC
    SQL
    rows = ShoplineOrder.connection.select_all(
      ShoplineOrder.sanitize_sql_array([sql, { from: @range.begin, to: @range.end }])
    ).to_a
    return [] if rows.empty?

    ids = rows.map { |r| r["cid"] }
    customers = ShoplineCustomer.where(id: ids).index_by(&:id)
    schedules = CustomerEatingSchedule.where(shopline_customer_id: ids).index_by(&:shopline_customer_id)
    spend = month_spend(ids)

    rows.filter_map do |r|
      c = customers[r["cid"]] or next
      Row.new(customer: c, eating_schedule: schedules[c.id], month_spend: spend[c.id].to_i,
              first_order: Order.new(number: r["f_no"], date: r["f_d"], amount: r["f_amt"].to_i, products: r["f_p"]),
              second_order: Order.new(number: r["s_no"], date: r["s_d"], amount: r["s_amt"].to_i, products: r["s_p"]))
    end
  end

  private

  # 第二張單那個月（以區間結束日的月份算）已付款金額，同一張單取 MAX(total_amount)
  def month_spend(ids)
    month = @range.end.to_date.beginning_of_month
    ShoplineOrder.connection.select_all(ShoplineOrder.sanitize_sql_array([<<~SQL, { ids: ids, from: month.beginning_of_day, to: month.end_of_month.end_of_day }])).to_a.to_h { |r| [r["cid"], r["amt"]] }
      SELECT cid, SUM(amt) amt FROM (
        SELECT shopline_customer_id cid, order_number, MAX(total_amount) amt FROM shopline_orders
        WHERE payment_status = '已付款' AND shopline_customer_id IN (:ids) AND order_date BETWEEN :from AND :to
        GROUP BY 1, 2) x GROUP BY 1
    SQL
  end
end

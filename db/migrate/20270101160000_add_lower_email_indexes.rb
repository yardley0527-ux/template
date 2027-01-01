# 很多查詢用 LOWER(TRIM(email)) 比對 email（正式站 email 大小寫／空白不一致），
# 沒有這個運算式索引時每次都要掃整張表（正式站 50 人的查詢也要 1 秒多）。
class AddLowerEmailIndexes < ActiveRecord::Migration[7.1]
  disable_ddl_transaction!

  def change
    add_index :shopline_orders, "LOWER(TRIM(email))", name: "index_shopline_orders_on_lower_trim_email", algorithm: :concurrently
    add_index :customer_purchase_summaries, "LOWER(TRIM(email))", name: "index_cps_on_lower_trim_email", algorithm: :concurrently
  end
end

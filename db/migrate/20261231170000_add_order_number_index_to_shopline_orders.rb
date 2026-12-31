# 已傳名單／每日名單回購成效用訂單號碼查整張訂單金額（order_number IN (...)），
# 之前只有 (email, order_number) 複合索引，每查一張單要掃整個索引約 40ms，頁面累積 30 秒以上。
class AddOrderNumberIndexToShoplineOrders < ActiveRecord::Migration[7.1]
  disable_ddl_transaction!

  def change
    add_index :shopline_orders, :order_number, algorithm: :concurrently, if_not_exists: true
  end
end

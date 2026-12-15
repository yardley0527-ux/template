# frozen_string_literal: true

require "test_helper"

class CrmProductNamePatternsTest < ActiveSupport::TestCase
  test "冰晶番茄篩選同時比對「番」「蕃」兩種寫法，其他產品不變" do
    assert_equal %w[%冰晶番茄% %冰晶蕃茄%], CrmProduct.product_name_like_patterns("冰晶番茄")
    assert_equal %w[%冰晶蕃茄% %冰晶番茄%], CrmProduct.product_name_like_patterns("冰晶蕃茄")
    assert_equal %w[%全能%], CrmProduct.product_name_like_patterns("全能")
  end

  test "用新寫法查得到品名是冰晶蕃茄的訂單" do
    ShoplineOrder.create!(order_number: "T1", product_name: "冰晶蕃茄10送1")
    ShoplineOrder.create!(order_number: "T2", product_name: "全能5")
    found = ShoplineOrder.where("product_name LIKE ANY (ARRAY[?])", CrmProduct.product_name_like_patterns("冰晶番茄")).pluck(:order_number)
    assert_equal ["T1"], found
  end
end

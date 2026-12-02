# frozen_string_literal: true

require "test_helper"

class NewCustomerReportsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "依月份算各產品新客" do
    admin = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "ncr_admin@test.com", username: "ncr_admin", password: "password123", role: admin)
    CrmProduct.create!(key: "ncr_turmeric", label: "薑黃測試", status: "confirmed", include_in_analysis: true, availability_status: "in_stock")
    y = Date.current.year
    # 新客：今年 1 月第一次買
    ShoplineOrder.create!(order_number: "#N1", email: "new@example.com", product_name: "薑黃測試3", quantity: 1, total_amount: 3000,
                          payment_status: "已付款", order_date: Time.utc(y, 1, 5, 12))
    # 舊客：去年就買過，今年 1 月再買不算新客
    ShoplineOrder.create!(order_number: "#N2", email: "old@example.com", product_name: "薑黃測試1", quantity: 1, total_amount: 1000,
                          payment_status: "已付款", order_date: Time.utc(y - 1, 6, 5, 12))
    ShoplineOrder.create!(order_number: "#N3", email: "old@example.com", product_name: "薑黃測試1", quantity: 1, total_amount: 1000,
                          payment_status: "已付款", order_date: Time.utc(y, 1, 8, 12))

    report = NewCustomerProductReport.new(y).result
    assert_equal 1, report.counts.dig("薑黃測試", Date.new(y, 1, 1))
    assert_equal 1, report.totals[Date.new(y, 1, 1)]

    get new_customer_reports_path
    assert_response :success
    assert_includes response.body, "薑黃測試"
    assert_includes response.body, "全部新客"
  end
end

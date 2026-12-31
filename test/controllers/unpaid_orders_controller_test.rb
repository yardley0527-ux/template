# frozen_string_literal: true

require "test_helper"

class UnpaidOrdersControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    admin = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "up_owner@test.com", username: "up_owner", password: "password123", role: admin)
    UnpaidOrders::Ingest.call([{ order_number: "#20261230131933541", payment_status: "付款失敗", email: "a@example.com",
                                 customer_name: "甲", payment_method: "信用卡分期付款", product_name: "全能12",
                                 quantity: 1, checkout_amount: 16_920, total_amount: 16_920 }])
    UnpaidCase.update_all(first_ordered_at: 1.hour.ago, case_date: Date.current)
    ShoplineOrder.create!(order_number: "#20260608010101000", email: "a@example.com", product_name: "全能3", quantity: 1,
                          checkout_amount: 4500, total_amount: 4500, payment_status: "已付款", order_date: Time.utc(2026, 6, 8))
  end

  test "列表、記錄聯絡、成效頁" do
    get unpaid_orders_path
    assert_response :success
    assert_includes response.body, "甲"
    assert_includes response.body, "舊客・買過 1 次"

    kase = UnpaidCase.sole
    post contact_unpaid_order_path(kase), params: { contact: { channel: "IG", result: "客人說會付款", note: "額度不夠" } }
    assert_response :redirect
    assert_equal "contacted", kase.reload.status
    assert_equal 1, kase.contact_count

    get unpaid_orders_path(tab: "contacted")
    assert_includes response.body, "額度不夠"

    get results_unpaid_orders_path
    assert_response :success
    assert_includes response.body, "月報"

    get results_unpaid_orders_path(period: "week")
    assert_response :success
    assert_includes response.body, "週（週一開始）"
  end
end

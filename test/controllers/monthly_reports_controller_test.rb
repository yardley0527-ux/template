# frozen_string_literal: true

require "test_helper"

class MonthlyReportsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "顯示兩張表" do
    admin = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "mr_admin@test.com", username: "mr_admin", password: "password123", role: admin)
    ShoplineOrder.create!(order_number: "#M1", email: "m@example.com", product_name: "PDRN1", quantity: 1, total_amount: 5000,
                          checkout_amount: 5000, payment_status: "已付款", order_date: Time.utc(Date.current.year, 1, 5, 12))
    get monthly_reports_path
    assert_response :success
    assert_includes response.body, "SL 總表｜歷史紀錄"
    assert_includes response.body, "SL 總表｜新舊客"
    assert_includes response.body, "5,000"
    assert_includes response.body, "三年同期比較"
    assert_includes response.body, "mr-best"
    assert_includes response.body, "付款方式排行"
  end
end

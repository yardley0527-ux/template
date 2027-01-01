# frozen_string_literal: true

require "test_helper"

class PeriodSpendingRankingsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    travel_to Time.zone.local(2026, 12, 31, 12, 0, 0)
    admin_role = Role.create!(key: "admin", name: "Admin")
    @admin = User.create!(email: "admin@test.com", username: "admin_t", password: "password123", role: admin_role)
    staff_role = Role.create!(key: "staff", name: "Staff")
    @staff = User.create!(email: "staff@test.com", username: "staff_t", password: "password123", role: staff_role)

    # 老客 11/1 就買過；12/29（週二）又買；新客 12/29 第一次買；12/30 另一位
    order!("old@x.com", Time.zone.local(2026, 11, 1, 10), 5_000, "A1", "全能")
    order!("old@x.com", Time.zone.local(2026, 12, 29, 10), 30_000, "A2", "全能", qty: 6)
    order!("new@x.com", Time.zone.local(2026, 12, 29, 21), 12_000, "B1", "PDRN", qty: 2)
    order!("c@x.com",   Time.zone.local(2026, 12, 30, 9), 8_000, "C1", "薑黃")
    ShoplineCustomer.create!(email: "old@x.com", full_name: "王老客", membership_level: "黑卡")
    ShoplineCustomer.create!(email: "new@x.com", full_name: "林新客", membership_level: "白卡")
    ShoplineCustomer.create!(email: "c@x.com",   full_name: "陳三號", membership_level: "金卡")
    sign_in @admin
  end

  teardown { travel_back }

  def order!(email, date, amount, number, product, qty: 1)
    ShoplineOrder.create!(order_number: number, email: email, product_name: product, payment_status: "已付款",
                          order_date: date, total_amount: amount, checkout_amount: amount, quantity: qty)
  end

  test "預設看最後有訂單的那天（日排行）" do
    get period_spending_rankings_path
    assert_response :success
    assert_includes response.body, "2026/12/30"
    assert_includes response.body, "陳三號"
    assert_not_includes response.body, "王老客"
  end

  test "日排行：依金額排名、標新舊客、列買了什麼" do
    get period_spending_rankings_path(period: "day", date: "2026-12-29")
    assert_response :success
    body = response.body
    assert body.index("王老客") < body.index("林新客"), "金額高的排前面"
    assert_includes body, "全能 ×6"
    assert_includes body, "PDRN ×2"
    assert_not_includes body, "陳三號"
  end

  test "週排行：週一到週日合起來" do
    get period_spending_rankings_path(period: "week", date: "2026-12-30")
    assert_response :success
    assert_includes response.body, "2026/12/28（一）–01/03（日）"
    %w[王老客 林新客 陳三號].each { |n| assert_includes response.body, n }
  end

  test "月排行＋只看新客" do
    get period_spending_rankings_path(period: "month", date: "2026-12-05", type: "new")
    assert_response :success
    assert_includes response.body, "2026 年 12 月"
    assert_includes response.body, "林新客"
    assert_not_includes response.body, "王老客"
  end

  test "只取前 10 名" do
    12.times { |i| order!("p#{i}@x.com", Time.zone.local(2026, 12, 30, 12), 1_000 + i, "P#{i}", "清纖粉") }
    get period_spending_rankings_path(period: "day", date: "2026-12-30")
    assert_select "tbody tr", 10
  end

  test "沒權限的人進不來" do
    sign_out @admin
    sign_in @staff
    get period_spending_rankings_path
    assert_redirected_to root_path
  end
end

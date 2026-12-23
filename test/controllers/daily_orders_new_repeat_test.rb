# frozen_string_literal: true

require "test_helper"

class DailyOrdersNewRepeatTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "nr_admin@test.com", username: "nr_admin", password: "password123", role: role)
    @day = Date.new(2026, 12, 22)
    def order(c, no, at, amt) = ShoplineOrder.create!(order_number: no, email: c.email, shopline_customer_id: c.id, payment_status: "已付款",
                                                      total_amount: amt, product_name: "全能12送1", quantity: 1, order_date: at)
    @lan = ShoplineCustomer.create!(email: "lan@example.com", full_name: "藍小姐", membership_level: "一般會員")
    order(@lan, "NR1", Time.zone.parse("2026-11-29 10:00"), 9000)
    order(@lan, "NR2", Time.zone.parse("2026-12-22 15:00"), 16000)          # 第二張、隔 23 天 → 要出現
    old = ShoplineCustomer.create!(email: "old@example.com", full_name: "老客")
    order(old, "NR3", Time.zone.parse("2026-06-01 10:00"), 5000)
    order(old, "NR4", Time.zone.parse("2026-12-22 11:00"), 5000)            # 第二張但隔太久 → 不出現
    third = ShoplineCustomer.create!(email: "third@example.com", full_name: "第三張")
    order(third, "NR5", Time.zone.parse("2026-12-01 10:00"), 3000)
    order(third, "NR6", Time.zone.parse("2026-12-10 10:00"), 3000)
    order(third, "NR7", Time.zone.parse("2026-12-22 12:00"), 3000)          # 第三張 → 不出現
  end

  test "剛回購的新客分頁：只列第二張單、第一張在 60 天內的人，附吃法表連結；本月滿 1.5 萬標交給 Chloe" do
    rows = NewRepeatCustomers.call(@day, @day)
    assert_equal ["藍小姐"], rows.map { |r| r.customer.full_name }
    assert_equal [9000, 16000, 16000], [rows[0].first_order.amount, rows[0].second_order.amount, rows[0].month_spend]

    get daily_orders_path(start_date: @day, end_date: @day, tab: "new_repeat")
    assert_response :success
    assert_includes response.body, "剛回購的新客（1）"
    assert_includes response.body, "藍小姐"
    assert_not_includes response.body, "老客"
    assert_includes response.body, "交給 Chloe"
    assert_select "a[href='#{customer_eating_schedule_path(@lan)}']", text: /做吃法表/

    CustomerEatingSchedule.create!(shopline_customer: @lan, meals_per_day: 2, items: [])
    get daily_orders_path(start_date: @day, end_date: @day, tab: "new_repeat")
    assert_includes response.body, "已做"
  end
end

# frozen_string_literal: true

require "test_helper"

class DailyOrdersRevisitListsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "rv_admin@test.com", username: "rv_admin", password: "password123", role: role)
    @day = Date.new(2026, 12, 22)
  end

  def order(c, no, at, amt)
    ShoplineOrder.create!(order_number: no, email: c.email, shopline_customer_id: c.id, payment_status: "已付款",
                          total_amount: amt, product_name: "全能12送1", quantity: 1, order_date: Time.zone.parse(at))
  end

  def customer(name, level = "一般會員") = ShoplineCustomer.create!(email: "#{name}@example.com", full_name: name, membership_level: level)

  test "破萬還沒做吃法表：只列破萬、沒吃法表、非皇冠非黑金卡；第一次就破萬排前面" do
    newbie = customer("新客破萬")
    order(newbie, "HS1", "2026-12-22 10:00", 12_000)
    repeat = customer("老客破萬", "銀卡")
    order(repeat, "HS0", "2026-10-01 10:00", 3_000)
    order(repeat, "HS2", "2026-12-22 11:00", 20_000)
    small = customer("沒破萬")
    order(small, "HS3", "2026-12-22 12:00", 9_999)
    done = customer("已做表")
    order(done, "HS4", "2026-12-22 12:00", 15_000)
    CustomerEatingSchedule.create!(shopline_customer: done, meals_per_day: 3, items: [])
    black = customer("黑卡客", "黑卡")
    order(black, "HS5", "2026-12-22 12:00", 30_000)

    rows = HighSpenderNoSchedule.call(@day, @day)
    assert_equal %w[新客破萬 老客破萬], rows.map { |r| r.customer.full_name }
    assert_equal [true, false], rows.map(&:first_time)

    get daily_orders_path(start_date: @day, end_date: @day, tab: "high_spender")
    assert_response :success
    assert_includes response.body, "破萬還沒做吃法表（2）"
    assert_includes response.body, "第一次就破萬"
    assert_not_includes response.body, "黑卡客"
    assert_select "a[href='#{customer_eating_schedule_path(newbie)}']", text: /做吃法表/
  end

  test "破萬還沒做吃法表：按已傳訊息後顯示已傳、排到最後，可以只看還沒傳" do
    sent = customer("已傳客")
    order(sent, "HT1", "2026-12-22 10:00", 30_000)
    todo = customer("還沒傳客")
    order(todo, "HT2", "2026-12-22 11:00", 12_000)

    post mark_eating_asked_daily_orders_path(customer_id: sent.id)
    assert sent.reload.customer_profile.eating_asked_at.present?
    follow_redirect!

    get daily_orders_path(start_date: @day, end_date: @day, tab: "high_spender")
    assert_includes response.body, "還沒傳（1）"
    assert_includes response.body, "已傳、等她回（1）"
    assert_includes response.body, "已詢問吃法時間"
    assert_operator response.body.index("還沒傳客"), :<, response.body.index("已傳客")

    get daily_orders_path(start_date: @day, end_date: @day, tab: "high_spender", sent: "todo")
    assert_includes response.body, "還沒傳客"
    assert_not_includes response.body, "已傳客"
  end

  test "回訪日到了（非皇冠）：每個品項看最新一筆，到期才列，皇冠會員不列" do
    due = customer("到期客", "黑卡")
    EatingFollowUp.create!(shopline_customer_id: due.id, product_key: "omnipotent", usage_note: "還有 8 瓶", next_on: Date.new(2026, 12, 1), created_at: 2.days.ago)
    redone = customer("已再回訪")
    EatingFollowUp.create!(shopline_customer_id: redone.id, product_key: "omnipotent", next_on: Date.new(2026, 12, 1), created_at: 2.days.ago)
    EatingFollowUp.create!(shopline_customer_id: redone.id, product_key: "omnipotent", restock_status: "not_now")
    later = customer("還沒到")
    EatingFollowUp.create!(shopline_customer_id: later.id, product_key: "omnipotent", next_on: 30.days.from_now.to_date)

    rows = RevisitDueCustomers.call(Date.new(2026, 12, 24))
    assert_equal ["到期客"], rows.map { |r| r.customer.full_name }
    assert_equal ["全能"], rows.first.items.map(&:label)

    get daily_orders_path(tab: "revisit_due")
    assert_response :success
    assert_includes response.body, "到期客"
    assert_includes response.body, "還有 8 瓶"
    assert_not_includes response.body, "已再回訪"
  end

  test "舊客黑卡：按「已詢問吃法時間」後變成已詢問，可以取消" do
    c = customer("黑卡待問", "黑卡")
    order(c, "BG0", "2026-09-01 10:00", 5_000)
    order(c, "BG1", "2026-12-22 10:00", 8_000)
    get daily_orders_path(start_date: @day, end_date: @day, tab: "old")
    assert_includes response.body, "⚠️ 還沒維護"
    post mark_eating_asked_daily_orders_path(customer_id: c.id)
    assert c.reload.customer_profile.eating_asked_at.present?
    get daily_orders_path(start_date: @day, end_date: @day, tab: "old")
    assert_includes response.body, "💬 已詢問吃法時間"
    post mark_eating_asked_daily_orders_path(customer_id: c.id, undo: 1)
    assert_nil c.reload.customer_profile.eating_asked_at
  end
end

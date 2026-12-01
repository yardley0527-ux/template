# frozen_string_literal: true

require "test_helper"

class MonthlyReportTest < ActiveSupport::TestCase
  def order(number, email, date, total:, checkout: total, status: "已付款")
    ShoplineOrder.create!(order_number: number, email: email, product_name: "PDRN1", quantity: 1, total_amount: total,
                          checkout_amount: checkout, payment_status: status, order_date: Time.utc(date.year, date.month, date.day, 12))
  end

  test "新舊客看全部歷史、IG 分身算同一人、新客回購只算當月第二張起、未付款不算" do
    ShoplineCustomer.create!(email: "a@example.com", instagram_account: "same_ig")
    ShoplineCustomer.create!(email: "b@example.com", instagram_account: " Same_IG ", member_registered_at: Time.zone.local(2026, 10, 3))
    ShoplineCustomer.create!(email: "c@example.com", instagram_account: "無")
    ShoplineCustomer.create!(email: "d@example.com", instagram_account: "無")

    order("#A0", "a@example.com", Date.new(2025, 12, 1), total: 1000)
    order("#B1", "B@example.com ", Date.new(2026, 10, 1), total: 5000)          # 分身去年買過→舊客
    order("#C1", "c@example.com", Date.new(2026, 10, 2), total: nil, checkout: 700)
    order("#C1", "c@example.com", Date.new(2026, 10, 2), total: nil, checkout: 300) # 整單空白→checkout 加總
    order("#C2", "c@example.com", Date.new(2026, 10, 9), total: 2000)            # 同月第二張→新客回購
    order("#D1", "d@example.com", Date.new(2026, 10, 5), total: 3000)            # 「無」不是同一人→新客
    order("#X1", "x@example.com", Date.new(2026, 10, 5), total: 9999, status: "未付款")

    oct = MonthlyReport.new(2026, today: Date.new(2026, 11, 15)).months.find { |m| m.month == Date.new(2026, 10, 1) }

    assert_equal 11_000.0, oct.revenue
    assert_equal 4, oct.orders
    assert_equal [3, 2, 1], [oct.customers, oct.new_customers, oct.old_customers]
    assert_equal [6000.0, 5000.0], [oct.new_amount, oct.old_amount]
    assert_equal [1, 2000.0], [oct.new_repeat_customers, oct.new_repeat_amount]
    assert_equal 1, oct.new_members
    assert_equal 67, oct.repeat_rate # 近 365 天：A/B 同一人 2 張、C 2 張、D 1 張
  end
end

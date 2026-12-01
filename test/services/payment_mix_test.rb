# frozen_string_literal: true

require "test_helper"

class PaymentMixTest < ActiveSupport::TestCase
  def order(number, method, date, total)
    ShoplineOrder.create!(order_number: number, email: "#{number}@example.com", product_name: "PDRN1", quantity: 1, total_amount: total,
                          checkout_amount: total, payment_method: method, payment_status: "已付款",
                          order_date: Time.utc(date.year, date.month, date.day, 12))
  end

  test "名稱合併、佔比、分期合計、跟上月比、斷單警示" do
    order("#P1", "銀行轉帳", Date.new(2026, 10, 3), 1000)
    order("#P2", "銀行轉帳／ATM", Date.new(2026, 10, 4), 1000)
    order("#P3", "中租 - zingala銀角零卡分期(6期)", Date.new(2026, 10, 5), 6000)
    order("#P4", "信用卡分期付款", Date.new(2026, 10, 6), 2000)
    order("#S1", "銀行轉帳／ATM", Date.new(2026, 9, 6), 5000)
    ShoplineOrder.create!(order_number: "#U1", email: "u@example.com", total_amount: 9999, payment_method: "LINE Pay",
                          payment_status: "未付款", order_date: Time.utc(2026, 10, 5, 12))

    mix = PaymentMix.new(Date.new(2026, 10, 1))
    transfer = mix.rows.find { |r| r.name == "銀行轉帳／ATM" }

    assert_equal 10_000.0, mix.total_amount
    assert_equal [2000.0, 2, 1000.0], [transfer.amount, transfer.orders, transfer.avg]
    assert_in_delta 20.0, transfer.share
    assert_in_delta(-80.0, transfer.vs_prev)
    assert_equal "中租零卡分期（6期）", mix.rows.first.name
    assert_in_delta 80.0, mix.split[:installment]
    assert_in_delta 60.0, mix.split[:zhongzu]
    assert_empty mix.gaps # 每種方式都不到 20 單，不看斷單
  end

  test "主要付款方式連續 7 天以上 0 單會警示" do
    (1..10).each { |d| 2.times { |i| order("#L#{d}#{i}", "LINE Pay", Date.new(2026, 9, d), 100) } }
    (25..30).each { |d| order("#M#{d}", "LINE Pay", Date.new(2026, 9, d), 100) }

    gap = PaymentMix.new(Date.new(2026, 9, 1)).gaps.first
    assert_equal ["LINE Pay", 14, Date.new(2026, 9, 11), Date.new(2026, 9, 24)], gap.values_at(:name, :days, :from, :to)
  end
end

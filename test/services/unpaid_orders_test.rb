# frozen_string_literal: true

require "test_helper"

class UnpaidOrdersTest < ActiveSupport::TestCase
  def raw(no, status, email: "a@example.com", method: "信用卡分期付款", product: "全能12", amount: 16_920)
    { order_number: no, payment_status: status, email: email, customer_name: "甲", phone: "0912000111",
      instagram_account: "a_ig", payment_method: method, product_name: product, quantity: 1,
      checkout_amount: amount, total_amount: amount, membership_level: "銀卡" }
  end

  def paid(no, email: "a@example.com", amount: 16_920)
    t = UnpaidOrders::Ingest.ordered_at_for(no)
    ShoplineOrder.create!(order_number: no, email: email, product_name: "全能12", quantity: 1, checkout_amount: amount,
                          total_amount: amount, payment_status: "已付款", order_date: Time.utc(t.year, t.month, t.day))
  end

  test "同一人同一天多次失敗合併成一筆，之後重新下單算自己付掉" do
    # 訂單號碼是 UTC：#20261230131933 = 台灣 12/30 21:19
    UnpaidOrders::Ingest.call([raw("#20261230131933541", "付款失敗"), raw("#20261230132054380", "付款失敗"),
                               raw("#20261230133940584", "未付款", method: "中租 - zingala銀角零卡分期(6期)")])
    assert_equal 3, UnpaidOrder.count
    kase = UnpaidCase.sole
    assert_equal Date.new(2026, 12, 30), kase.case_date
    assert_equal 3, kase.attempts
    assert_equal "中租零卡分期", kase.reason
    assert_equal "pending", kase.status

    paid("#20261230134500000")
    UnpaidOrders::Resolve.call(now: Time.zone.parse("2026-12-31 09:00"))
    assert_equal "self_paid", kase.reload.status
  end

  test "聯絡後 7 天內原訂單付款算回來買；超過 7 天沒付算沒回來" do
    UnpaidOrders::Ingest.call([raw("#20261230131933541", "未付款"), raw("#20261230131933999", "未付款", email: "b@example.com")])
    a, b = UnpaidCase.order(:email).to_a
    [a, b].each { |k| k.update!(contacted_at: Time.zone.parse("2026-12-31 10:00"), contact_count: 1) }

    paid("#20261230131933541") # 原訂單後來付了
    UnpaidOrders::Resolve.call(now: Time.zone.parse("2027-01-01 09:00"))
    assert_equal "recovered", a.reload.status
    assert a.paid_same_order
    assert_equal "contacted", b.reload.status

    UnpaidCase.refresh_time_statuses!(now: Time.zone.parse("2027-01-08 11:00"))
    assert_equal "not_recovered", b.reload.status
  end

  test "黑名單客人不聯絡" do
    c = ShoplineCustomer.create!(email: "a@example.com")
    CustomerProfile.create!(shopline_customer: c, blacklisted: true)
    UnpaidOrders::Ingest.call([raw("#20261230131933541", "付款失敗")])
    assert_equal "excluded", UnpaidCase.sole.status
  end
end

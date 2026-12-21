require "test_helper"

class CrownMemberSyncTest < ActiveSupport::TestCase
  setup do
    @c = ShoplineCustomer.create!(email: "crown-test@example.com", full_name: "皇冠測試")
    @n = 0
  end

  def buy(month_str, amount)
    @n += 1
    ShoplineOrder.create!(order_number: "CROWN#{@n}", email: @c.email, shopline_customer_id: @c.id,
                          payment_status: "已付款", total_amount: amount, product_name: "全能1",
                          order_date: Time.zone.parse("#{month_str}-15 12:00"))
  end

  def sync(today) = CrownMemberSync.call(today: Date.parse(today))

  test "連續 2 個月每月滿 2 萬才上榜" do
    buy("2026-10", 25_000)
    sync("2026-11-20")
    assert_nil CrownMember.find_by(shopline_customer_id: @c.id)

    buy("2026-11", 20_000)
    sync("2026-11-20")
    m = CrownMember.find_by(shopline_customer_id: @c.id)
    assert_equal 2, m.streak
    assert_equal %w[2026-10 2026-11], m.months
  end

  test "一個月沒達標還保留，連續 2 個整月沒達標就拿掉" do
    buy("2026-09", 30_000)
    buy("2026-10", 30_000)
    buy("2026-11", 5_000)
    sync("2026-12-10")
    assert CrownMember.exists?(shopline_customer_id: @c.id), "只有 11 月沒達標，12 月還沒過完，要保留"

    sync("2027-01-05")
    assert_not CrownMember.exists?(shopline_customer_id: @c.id), "11、12 月兩個整月沒達標，要拿掉"
  end

  test "連續 3 個月顯示 3" do
    %w[2026-10 2026-11 2026-12].each { |m| buy(m, 22_000) }
    sync("2026-12-21")
    assert_equal 3, CrownMember.find_by(shopline_customer_id: @c.id).streak
  end
end

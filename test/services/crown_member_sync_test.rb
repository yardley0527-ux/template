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
  def member = CrownMember.find_by(shopline_customer_id: @c.id)

  test "連續 2 個月每月滿 2 萬是黃金，滿 3 萬是鑽石" do
    buy("2026-10", 25_000)
    sync("2026-11-20")
    assert_nil member

    buy("2026-11", 20_000)
    sync("2026-11-20")
    assert_equal "gold", member.tier
    assert_equal 2, member.streak

    buy("2026-12", 35_000)
    buy("2027-01", 30_000)
    sync("2027-01-20")
    assert_equal "diamond", member.tier
    assert_equal "diamond", member.best_tier
    assert_equal 4, member.gold_longest
    assert_equal 2, member.diamond_longest
  end

  test "連續 2 個整月沒達鑽石但還有黃金就降級，再 2 個整月沒達黃金就取消、歷史保留" do
    buy("2026-07", 30_000)
    buy("2026-08", 30_000)
    buy("2026-09", 22_000)
    buy("2026-10", 22_000)
    sync("2026-09-10")
    assert_equal "diamond", member.tier

    sync("2026-11-05")
    assert_equal "gold", member.tier, "9、10 月兩個整月沒達 3 萬，降黃金"
    assert_equal "diamond", member.previous_tier
    assert_equal %w[2026-11], member.missed_months, "降黃金後看黃金標準：只有本月還沒達標"

    sync("2026-12-10")
    assert_equal "gold", member.tier, "只有 11 月沒達標，12 月還沒過完，保留"

    sync("2027-01-05")
    assert_nil member.tier, "11、12 月兩個整月沒達 2 萬，取消"
    assert_equal "diamond", member.best_tier
    assert_equal 4, member.gold_longest
    assert_equal Date.new(2026, 10, 1), member.gold_last_month
    assert_equal %w[2026-11 2026-12 2027-01], member.missed_months
  end
end

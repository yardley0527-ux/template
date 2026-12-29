# frozen_string_literal: true

require "test_helper"

class CrownMemberSyncSingleMonthTest < ActiveSupport::TestCase
  def order(c, no, date, amt)
    ShoplineOrder.create!(shopline_customer: c, order_number: no, order_date: date, total_amount: amt, payment_status: "已付款")
  end

  test "一個月滿 6 萬算鑽石、滿 4 萬算黃金；預設規則不變；連續 2 個整月沒達標就取消" do
    today = Date.new(2026, 12, 29)
    big = ShoplineCustomer.create!(full_name: "大單", email: "b@x.com")
    order(big, "B1", Time.zone.parse("2026-12-28 20:33"), 101_289)
    mid = ShoplineCustomer.create!(full_name: "四萬", email: "m@x.com")
    order(mid, "M1", Time.zone.parse("2026-12-10 12:00"), 30_000)
    order(mid, "M2", Time.zone.parse("2026-12-20 12:00"), 15_000)
    old = ShoplineCustomer.create!(full_name: "舊大單", email: "o@x.com")
    order(old, "O1", Time.zone.parse("2026-09-10 12:00"), 80_000)

    assert_empty CrownMemberSync.new(today).build_rows
    rows = CrownMemberSync.new(today, single_month: true).build_rows
    assert_equal "diamond", rows[big.id][:tier]
    assert_equal "gold", rows[mid.id][:tier]
    assert_nil rows[old.id][:tier]
  end
end

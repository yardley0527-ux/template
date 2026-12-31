# frozen_string_literal: true

require "test_helper"

class MemberContactsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    Rails.cache.clear
    admin = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "mc_admin@test.com", username: "mc_admin", password: "password123", role: admin)
    today = Date.current
    mk = ->(sid, em, lv, exp = nil) { ShoplineCustomer.create!(shopline_id: sid, email: em, full_name: sid, membership_level: lv, membership_expiry_date: exp) }
    od = ->(no, em, d, amt) { ShoplineOrder.create!(order_number: no, email: em, product_name: "全能1", quantity: 1, total_amount: amt, checkout_amount: amt, payment_status: "已付款", order_date: d.to_time.change(hour: 12)) }
    mk.("S1", "active@x.com", "一般會員"); od.("#1", "active@x.com", today - 10, 3000); od.("#2", "active@x.com", today - 200, 2000)
    mk.("S2", "warn@x.com", "一般會員");   od.("#3", "warn@x.com", today - 120, 7000)
    mk.("S3", "pool@x.com", "一般會員");   od.("#4", "pool@x.com", today - 700, 1000)
    mk.("S4", "never@x.com", "一般會員")
    mk.("S5", "white@x.com", "白卡", today + 20); od.("#5", "white@x.com", today - 30, 60_000)
  end

  test "五段分群顯示人數和累積消費" do
    get member_contacts_path
    assert_response :success
    %w[活躍 警戒 沈默 流失池 從沒買過 買過\ 2\ 次以上 每月看四個數字 天內到期].each do |t|
      assert_includes response.body, t.delete("\\")
    end
    seg = MemberSegments.new
    assert_equal 1, seg.sum(band: "active", level: "一般會員")[:n]
    assert_equal 5000, seg.sum(band: "active", level: "一般會員")[:amt]
    assert_equal 1, seg.sum(band: "warn")[:n]
    assert_equal 1, seg.sum(band: "pool")[:n]
    assert_equal 1, seg.sum(band: "never", pc: "0")[:n]
    assert_equal 1, seg.sum(level: "一般會員", pc: "2+")[:n]
    white = seg.expiring.find { |e| e[:level] == "白卡" }
    assert_equal [1, 1], [white[:n], white[:kept]]
  end

  test "匯出指定分段" do
    get member_contacts_export_path(band: "warn")
    assert_response :success
    assert_includes response.body, "warn@x.com"
    assert_includes response.body, "警戒（91–180 天）"
    refute_includes response.body, "active@x.com"
  end
end

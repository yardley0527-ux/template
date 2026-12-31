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

  test "到期預警名單依還差多少排序並排除黑名單" do
    today = Date.current
    ShoplineCustomer.create!(shopline_id: "S6", email: "silver@x.com", full_name: "銀卡快到", membership_level: "銀卡", membership_expiry_date: today + 10)
    ShoplineOrder.create!(order_number: "#6", email: "silver@x.com", product_name: "預購-全能6送1", quantity: 7, total_amount: 95_000,
                          checkout_amount: 95_000, payment_status: "已付款", order_date: (today - 40).to_time.change(hour: 12))
    bad = ShoplineCustomer.create!(shopline_id: "S7", email: "bad@x.com", full_name: "黑名單客", membership_level: "金卡", membership_expiry_date: today + 5)
    CustomerProfile.create!(shopline_customer: bad, blacklisted: true)
    get member_contacts_expiring_path(status: "all")
    assert_response :success
    body = response.body
    assert_includes body, "銀卡快到"
    assert_includes body, "$5,000"
    assert_includes body, "全能"
    assert_includes body, "已達門檻"
    refute_includes body, "<a target=\"_blank\" rel=\"noopener\" href=\"/customers/#{bad.id}\">"
    assert_includes body, "黑名單／負向標籤 1 人（黑名單客）"
  end

  test "新客第二單名單：第 20–40 天還沒回購的新客＋建議產品" do
    today = Date.current
    ShoplineCustomer.create!(shopline_id: "S8", email: "new@x.com", full_name: "全能新客", membership_level: "一般會員")
    CustomerPurchaseSummary.create!(email: "new@x.com", identity_key: "k-new", first_series: "全能", first_product: "全能12送1",
                                    first_bottles: 13, first_amount: 19_800, first_date: (today - 30).to_time, purchase_count: 1)
    CustomerPurchaseSummary.create!(email: "old1@x.com", identity_key: "k-old1", first_series: "全能", first_product: "全能6送1",
                                    first_date: (today - 100).to_time, second_date: (today - 80).to_time, second_series: "代謝錠", purchase_count: 2)
    CustomerPurchaseSummary.create!(email: "early@x.com", identity_key: "k-early", first_series: "全能", first_product: "全能1",
                                    first_date: (today - 5).to_time, purchase_count: 1)
    get member_contacts_second_order_path
    assert_response :success
    assert_includes response.body, "全能新客"
    assert_includes response.body, "第 30 天"
    assert_includes response.body, "代謝錠 100%"
    refute_includes response.body, "early@x.com"
  end
end

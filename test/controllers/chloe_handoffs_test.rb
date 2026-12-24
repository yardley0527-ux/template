# frozen_string_literal: true

require "test_helper"

class ChloeHandoffsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    @user = User.create!(email: "handoff@test.com", username: "handoff", password: "password123", role: role)
    sign_in @user
    @today = Time.current.in_time_zone("Asia/Taipei").to_date
    @month = @today.beginning_of_month
    @c = ShoplineCustomer.create!(email: "near@example.com", full_name: "差一點客")
    CrownMember.create!(shopline_customer: @c, tier: "gold", best_tier: "gold", streak: 3, gold_longest: 3, diamond_longest: 0,
                        gold_months: [], diamond_months: [], missed_months: [@month << 1, @month].map { |d| d.strftime("%Y-%m") })
    ShoplineOrder.create!(order_number: "HO1", email: @c.email, shopline_customer_id: @c.id, payment_status: "已付款",
                          total_amount: 17_000, product_name: "全能12", quantity: 1, order_date: Time.current)
  end

  test "差 $5,000 以內的皇冠會員：按了已告知 Chloe 就顯示誰、哪天告知" do
    get crown_members_path(view: "today")
    assert_response :success
    assert_includes response.body, "交給 Chloe"
    assert_includes response.body, "已在 LINE 告知 Chloe"

    assert_difference -> { ChloeHandoff.count }, 1 do
      post customer_chloe_handoffs_path(@c), params: { reason: "near_crown", back: "/crown_members?view=today" }
    end
    assert_redirected_to "/crown_members?view=today"
    assert_equal @user, ChloeHandoff.last.user

    get crown_members_path(view: "today")
    assert_includes response.body, "已告知 Chloe 接手"
    assert_not_includes response.body, "已在 LINE 告知 Chloe"
  end

  test "不接受外部網址當回去的頁面、不接受亂填的原因" do
    post customer_chloe_handoffs_path(@c), params: { reason: "near_crown", back: "//evil.example.com" }
    assert_no_match "evil", response.location.to_s
    assert_no_difference -> { ChloeHandoff.count } do
      post customer_chloe_handoffs_path(@c), params: { reason: "whatever" }
    end
  end
end

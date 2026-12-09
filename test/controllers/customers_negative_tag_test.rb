# frozen_string_literal: true

require "test_helper"

class CustomersNegativeTagTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  TAG = "購物金高依賴"

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "neg_owner@test.com", username: "neg_owner", password: "password123", role: role)
    @tagged = ShoplineCustomer.create!(email: "tagged@example.com", full_name: "貼標客", current_shopping_credits: 500)
    @normal = ShoplineCustomer.create!(email: "normal@example.com", full_name: "一般客", current_shopping_credits: 500)
    CustomerProfile.create!(shopline_customer_id: @tagged.id, negative_tags: [TAG])
  end

  test "客人列表可以篩選並顯示負向標籤" do
    get customers_path(negative_tag: TAG)
    assert_response :success
    assert_includes response.body, "貼標客"
    assert_not_includes response.body, "一般客"
    assert_includes response.body, "⛔ #{TAG}"
  end

  test "編輯頁可以貼上和拿掉，並留下紀錄" do
    get edit_customer_path(@normal, section: "notes")
    assert_select "input[type=checkbox][value=?]", TAG

    assert_difference -> { CustomerEditLog.where(customer_id: @normal.id).count }, 1 do
      patch customer_path(@normal), params: { section: "notes", customer_profile: { negative_tags: ["", TAG] } }
    end
    assert_equal [TAG], @normal.reload.customer_profile.negative_tags
    get customer_path(@normal)
    assert_includes response.body, "不主動聯絡"

    patch customer_path(@normal), params: { section: "notes", customer_profile: { negative_tags: [""] } }
    assert_empty @normal.reload.customer_profile.negative_tags
  end

  test "購物金即將歸 0 的提醒匯出照列貼標的人，並標註負向標籤" do
    [@tagged, @normal].each_with_index do |c, i|
      ShoplineOrder.create!(order_number: "#NEG#{i}", email: c.email, product_name: "全能1", payment_status: "已付款",
                            order_date: Date.today - 356, quantity: 1, total_amount: 1880)
    end
    get export_credits_expiring_customers_path(format: :csv)
    body = response.body.dup.force_encoding("UTF-8")
    assert_includes body, "一般客"
    assert_includes body, "貼標客"
    assert_includes body, TAG
  end
end

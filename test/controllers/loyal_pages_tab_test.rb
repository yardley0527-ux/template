# frozen_string_literal: true

require "test_helper"

# 2026-12-04 整合：產品忠實客＋產品高破萬次數客人共用「回購常客」分頁列
class LoyalPagesTabTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    admin_role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "loyal-tab@test.com", username: "loyal_tab", password: "password123", role: admin_role)
  end

  test "loyal customers page shows the shared tab bar" do
    get loyal_customers_path
    assert_response :success
    assert_select "ul.nav-pills a.nav-link.active", text: "產品忠實客"
    assert_select "ul.nav-pills a.nav-link[href=?]", product_high_value_customers_path
  end

  test "product high value customers page shows the shared tab bar" do
    get product_high_value_customers_path
    assert_response :success
    assert_select "ul.nav-pills a.nav-link.active", text: "產品高破萬次數客人"
  end
end

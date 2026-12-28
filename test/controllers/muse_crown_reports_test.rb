# frozen_string_literal: true

require "test_helper"

class MuseCrownReportsTest < ActionDispatch::IntegrationTest
  setup do
    @account = MuseAccount.create!(product_name: "公司 Chloe IG", can_query_members: true)
    @auth = { "Authorization" => "Bearer #{@account.webhook_token}" }
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    @user = User.create!(email: "cr@test.com", username: "婉鈞", password: "password123", role: role)
  end

  test "列出今天同事在 CRM 記的皇冠跟進與回訪；沒勾可查會員的金鑰不能讀" do
    c = ShoplineCustomer.create!(full_name: "蔡華甄", instagram_account: "https://www.instagram.com/sea312981/", email: "s@x.com")
    CrownMember.create!(shopline_customer_id: c.id, tier: "diamond", best_tier: "diamond")
    CrownFollowUp.create!(shopline_customer: c, user: @user, situation: "running_low", reply: "私密粉要補", next_follow_up_on: Date.current + 7)
    EatingFollowUp.create!(shopline_customer_id: c.id, user: @user, product_key: "omnipotent", usage_note: "還很多", next_on: Date.current + 30)
    other = ShoplineCustomer.create!(full_name: "非皇冠", email: "o@x.com")
    CrownFollowUp.create!(shopline_customer: other, user: @user, situation: "no_reply", next_follow_up_on: Date.current + 2)

    get "/muse/crown_report", headers: @auth
    assert_response :success
    body = response.parsed_body
    assert_equal 1, body["summary"]["processed"]
    p = body["people"].first
    assert_equal "蔡華甄", p["name"]
    assert_equal "sea312981", p["ig_account"]
    assert_equal "婉鈞", p["follow_ups"].first["by"]
    assert_equal "快吃完了", p["follow_ups"].first["situation"]
    assert_equal "還很多", p["revisits"].first["usage"]

    get "/muse/crown_report", params: { date: "2020-01-01" }, headers: @auth
    assert_equal 0, response.parsed_body["summary"]["processed"]

    @account.update!(can_query_members: false)
    get "/muse/crown_report", headers: @auth
    assert_response :forbidden
  end
end

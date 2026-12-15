# frozen_string_literal: true

require "test_helper"

class MuseMembersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @account = MuseAccount.create!(product_name: "測試", can_query_members: true)
    @auth = { "Authorization" => "Bearer #{@account.webhook_token}" }
    # 同一個 IG 兩筆顧客（分身）：合併
    @a = ShoplineCustomer.create!(full_name: "舊帳號", instagram_account: "https://www.instagram.com/Gina282189/", membership_level: "白卡",
                                  phone: "0911", email: "old@x.com")
    @b = ShoplineCustomer.create!(full_name: "許小姐", instagram_account: "@gina282189", membership_level: "黑卡",
                                  phone: "0922", email: "new@x.com")
    CustomerProfile.create!(shopline_customer: @b, product_tags: ["全能B群"], health_tags: ["失眠"], notes: "內部備註")
    ShoplineOrder.create!(shopline_customer: @a, order_number: "A1", order_date: Date.new(2026, 1, 5), total_amount: 1000)
    ShoplineOrder.create!(shopline_customer: @b, order_number: "B1", order_date: Date.new(2026, 11, 1), total_amount: 5000)
    ShoplineOrder.create!(shopline_customer: @b, order_number: "B1", order_date: Date.new(2026, 11, 1), total_amount: nil) # 同訂單第二行
    ShoplineCustomer.create!(full_name: "佔位", instagram_account: "無", membership_level: "金卡")
  end

  teardown { ENV.delete("MUSE_SHARE_CONTACT") }

  test "金鑰錯誤回 401 JSON" do
    get "/muse/members", params: { ig_account: "gina282189" }, headers: { "Authorization" => "Bearer #{'x' * 40}" }
    assert_response :unauthorized
    assert_equal({ "ok" => false, "error" => "金鑰錯誤" }, response.parsed_body)
  end

  test "單筆查詢：分身合併、訂單金額按訂單算、個資預設不給、健康標籤不給" do
    get "/muse/members", params: { ig_account: "@GINA282189" }, headers: @auth
    assert_response :ok
    m = response.parsed_body["member"]
    assert response.parsed_body["found"]
    assert_equal "gina282189", m["ig_account"]
    assert_equal "許小姐", m["name"]
    assert_equal "黑卡", m["level"]
    assert_equal 2, m["total_orders"]
    assert_equal 6000, m["total_spent"]
    assert_equal "2026-11-01", m["last_order_at"]
    assert_equal ["全能B群"], m["tags"]
    assert_nil m["phone"]
    assert_nil m["email"]
    assert_nil m["note"]
    assert_equal 2, m["merged_customers"]
  end

  test "MUSE_SHARE_CONTACT=1 才給電話 email 備註" do
    ENV["MUSE_SHARE_CONTACT"] = "1"
    get "/muse/members", params: { ig_account: "gina282189" }, headers: @auth
    m = response.parsed_body["member"]
    assert_equal ["0922", "new@x.com", "內部備註"], [m["phone"], m["email"], m["note"]]
  end

  test "查無此人 found false；缺參數或佔位字回 400" do
    get "/muse/members", params: { ig_account: "nobody_here" }, headers: @auth
    assert_equal({ "ok" => true, "found" => false }, response.parsed_body)

    get "/muse/members", headers: @auth
    assert_response :bad_request
    get "/muse/members", params: { ig_account: "無" }, headers: @auth
    assert_response :bad_request
    assert_equal false, response.parsed_body["ok"]
  end

  test "批次查詢照順序回傳；格式錯回 400" do
    post "/muse/members/query", params: { ig_accounts: ["gina282189", "nobody_here", "na"] }.to_json,
         headers: @auth.merge("CONTENT_TYPE" => "application/json")
    assert_response :ok
    results = response.parsed_body["results"]
    assert_equal [true, false, false], results.map { |r| r["found"] }
    assert_equal "黑卡", results[0]["level"]
    assert_equal({ "ig_account" => "nobody_here", "found" => false }, results[1])
    assert results[2]["error"]

    post "/muse/members/query", params: { foo: 1 }.to_json, headers: @auth.merge("CONTENT_TYPE" => "application/json")
    assert_response :bad_request
  end

  test "沒勾可查會員的金鑰回 403，不查也不記錄" do
    other = MuseAccount.create!(product_name: "代謝錠")
    get "/muse/members", params: { ig_account: "gina282189" }, headers: { "Authorization" => "Bearer #{other.webhook_token}" }
    assert_response :forbidden
    assert_equal false, response.parsed_body["ok"]
    assert_equal 0, MuseMemberQuery.count
  end

  test "每次查詢都留紀錄：哪把金鑰、查了哪些 IG、查到幾位" do
    get "/muse/members", params: { ig_account: "gina282189" }, headers: @auth
    post "/muse/members/query", params: { ig_accounts: ["gina282189", "nobody_here"] }.to_json,
         headers: @auth.merge("CONTENT_TYPE" => "application/json")
    logs = MuseMemberQuery.order(:id).to_a
    assert_equal 2, logs.size
    assert_equal [@account.id] * 2, logs.map(&:muse_account_id)
    assert_equal ["單筆查詢", "批次查詢"], logs.map(&:endpoint)
    assert_equal ["gina282189", "nobody_here"], logs[1].ig_accounts
    assert_equal [1, 2], logs.map(&:queried_count)
    assert_equal [1, 1], logs.map(&:found_count)
  end

  test "每天上限：超過回 429，不查也不記錄；隔天重算" do
    MuseMemberQuery.create!(muse_account: @account, endpoint: "批次查詢", queried_count: MuseMemberQuery::DAILY_LIMIT - 1,
                            created_at: Time.current)
    MuseMemberQuery.create!(muse_account: @account, endpoint: "批次查詢", queried_count: 200, created_at: 2.days.ago)

    post "/muse/members/query", params: { ig_accounts: ["a_one", "a_two"] }.to_json,
         headers: @auth.merge("CONTENT_TYPE" => "application/json")
    assert_response :too_many_requests
    assert_equal MuseMemberQuery::DAILY_LIMIT - 1, response.parsed_body["used_today"]
    assert_equal 2, MuseMemberQuery.count

    get "/muse/members", params: { ig_account: "gina282189" }, headers: @auth
    assert_response :ok
    assert_equal MuseMemberQuery::DAILY_LIMIT, MuseMemberQuery.used_today(@account)
  end
end

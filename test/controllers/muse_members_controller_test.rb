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

  test "瓶數：組合拆開、送／+ 算贈品、成對重複行只算一次、未付款不算、分身合併、單筆才給最近訂單" do
    c1 = ShoplineCustomer.create!(full_name: "瓶數客", instagram_account: "bottle_fan", membership_level: "白卡")
    c2 = ShoplineCustomer.create!(full_name: "瓶數客分身", instagram_account: "@Bottle_Fan")
    line = ->(c, no, date, name, amount, qty: 1, paid: "已付款") {
      ShoplineOrder.create!(shopline_customer: c, order_number: no, order_date: date, product_name: name, quantity: qty,
                            checkout_amount: amount, payment_status: paid)
    }
    line.(c1, "O1", Date.new(2026, 3, 1), "代謝錠1薑黃2全能2", 5000)
    line.(c1, "O2", Date.new(2026, 6, 1), "全能6+1", 9000)
    line.(c1, "O2", Date.new(2026, 6, 1), "薑黃3", 3000)
    line.(c1, "O2", Date.new(2026, 6, 1), "薑黃3送1", 3000)
    line.(c2, "O3", Date.new(2026, 12, 1), "預購-全能12送1", 16820)
    line.(c2, "O3", Date.new(2026, 12, 1), "穀胱甘肽10送2加送面膜", 18000)
    line.(c2, "O4", Date.new(2026, 12, 5), "全能24送2", 30000, paid: "已退款")

    get "/muse/members", params: { ig_account: "bottle_fan" }, headers: @auth
    m = response.parsed_body["member"]
    assert_equal [20, 2, 22], m.values_at("complete_capsule_paid_bottles", "complete_capsule_gift_bottles", "complete_capsule_total_bottles")
    assert_equal 13, m["complete_capsule_last_order_bottles"]
    assert_equal "2026-12-01", m["complete_capsule_last_order_at"]

    capsule = m["product_summary"].first
    assert_equal "complete_capsule", capsule["product_code"]
    assert_equal 3, capsule["order_count"]
    assert_equal "2026-03-01", capsule["first_order_at"]
    assert_equal [12, 1], capsule.values_at("last_order_paid_quantity", "last_order_gift_quantity")
    assert capsule["data_complete"]
    by_code = m["product_summary"].index_by { |p| p["product_code"] }
    assert_equal [5, 1, 6], by_code["turmeric"].values_at("paid_quantity", "gift_quantity", "total_quantity")
    assert_equal [10, 2], by_code["glutathione"].values_at("paid_quantity", "gift_quantity")
    assert_equal [0, 1], by_code["face_mask"].values_at("paid_quantity", "gift_quantity")
    assert_equal 1, by_code["metabolic_tablet"]["paid_quantity"]
    assert_equal 1000, by_code["metabolic_tablet"]["total_spent"] # 組合 $5,000 依付費瓶數 1:2:2 分攤

    recent = m["recent_orders"]
    assert_equal %w[2026-12-01 2026-06-01 2026-03-01], recent.map { |o| o["order_at"] }
    assert_equal 3, recent.last["items"].size
    assert_equal "2024-01-01", m["order_history_since"]

    post "/muse/members/query", params: { ig_accounts: ["bottle_fan"] }.to_json,
         headers: @auth.merge("CONTENT_TYPE" => "application/json")
    r = response.parsed_body["results"].first
    assert_equal 22, r["complete_capsule_total_bottles"]
    assert r["product_summary"].any?
    assert_nil r["recent_orders"]
  end

  test "沒買過全能膠囊瓶數回 0" do
    get "/muse/members", params: { ig_account: "gina282189" }, headers: @auth
    m = response.parsed_body["member"]
    assert_equal 0, m["complete_capsule_total_bottles"]
    assert_equal [], m["product_summary"]
  end
end

# frozen_string_literal: true

require "test_helper"

class AespaWorklogsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "wl@test.com", username: "婉鈞", password: "password123", role: role)
    @account = MuseAccount.create!(product_name: "公司 Chloe IG", can_query_members: true)
    @day = Date.new(2026, 12, 22)
  end

  def customer(name, ig) = ShoplineCustomer.create!(email: "#{name}@example.com", full_name: name, membership_level: "銀卡", instagram_account: ig)

  def order(c, no, amt)
    ShoplineOrder.create!(order_number: no, email: c.email, shopline_customer_id: c.id, payment_status: "已付款",
                          total_amount: amt, product_name: "全能12送1", quantity: 1, order_date: Time.zone.parse("2026-12-22 10:00"))
  end

  test "IG 聊過：CRM 同步的官方私訊和 aespa 送來的私訊都算" do
    IgConversation.create!(account_key: "chloechao0527", conversation_id: "c1", customer_igsid: "1", customer_username: "Meta_Chat", last_message_at: Time.zone.parse("2026-12-20 10:00"))
    MuseRecord.ingest!(@account, { "type" => "IG私訊", "id" => "dm1", "ig_account" => "@muse_chat", "last_message_at" => "2026-12-21" })
    h = IgChatHistory.call(["@meta_chat", "https://www.instagram.com/muse_chat/", "never_chat", "無"])
    assert_equal %w[meta_chat muse_chat], h.keys.sort
    assert_equal Date.new(2026, 12, 21), h["muse_chat"].last_on
    assert_equal ["公司 Chloe IG"], h["muse_chat"].accounts
  end

  test "破萬還沒做吃法表：標出 IG 從沒聊過，可以只看從沒聊過" do
    never = customer("沒聊過", "never_chat")
    order(never, "W1", 12_000)
    talked = customer("聊過", "talked_ig")
    order(talked, "W2", 13_000)
    noig = customer("沒填IG", nil)
    order(noig, "W3", 14_000)
    IgConversation.create!(account_key: "shengting_official", conversation_id: "c2", customer_igsid: "2", customer_username: "talked_ig", last_message_at: Time.zone.parse("2026-12-20 10:00"))

    get daily_orders_path(start_date: @day, end_date: @day, tab: "high_spender")
    assert_response :success
    assert_includes response.body, "🔕 IG 從沒聊過（1）"
    assert_includes response.body, "💬 有聊過（1）"
    assert_includes response.body, "❓ 沒填 IG 帳號（1）"

    get daily_orders_path(start_date: @day, end_date: @day, tab: "high_spender", ig_chat: "never")
    assert_includes response.body, "沒聊過"
    assert_not_includes response.body, ">聊過</a>"
    assert_not_includes response.body, "沒填IG"
  end

  test "工作紀錄：名單對會員、打勾處理，aespa 重送保留勾；aespa 讀得到進度" do
    c = customer("王小美", "xiaomei")
    payload = { "type" => "工作紀錄", "id" => "worklog-1", "date" => "2026-12-29", "title" => "破萬新客有 2 位沒在 IG 聊過",
                "asked" => "找破萬新客沒聊過的", "conclusion" => "先打招呼", "next_steps" => ["傳問候"],
                "customers" => [{ "ig_account" => "@xiaomei", "note" => "第一次買 $12,800" }, { "ig_account" => "nobody_ig" }] }
    r = MuseRecord.ingest!(@account, payload)

    get worklogs_muse_records_path
    assert_response :success
    assert_includes response.body, "破萬新客有 2 位沒在 IG 聊過"
    assert_includes response.body, "王小美"
    assert_includes response.body, "CRM 找不到這個 IG"
    assert_includes response.body, "已處理 0 / 2"

    post worklog_done_muse_record_path(r, ig: "xiaomei", done: "1")
    assert_equal "婉鈞", r.reload.payload.dig("crm_done", "xiaomei", "by")
    MuseRecord.ingest!(@account, payload.merge("conclusion" => "改過的結論"))
    assert r.reload.payload.dig("crm_done", "xiaomei")
    get worklogs_muse_records_path(date: "2026-12-29")
    assert_includes response.body, "已處理 1 / 2"
    assert_includes response.body, "改過的結論"

    get "/muse/crown_report", headers: { "Authorization" => "Bearer #{@account.webhook_token}" }
    w = response.parsed_body["worklogs"].first
    assert_equal [1, 2], [w["done"], w["total"]]
    assert_equal ["nobody_ig"], w["not_done"]

    post worklog_done_muse_record_path(r, ig: "xiaomei", done: "0")
    assert_nil r.reload.payload.dig("crm_done", "xiaomei")
    assert c
  end
end

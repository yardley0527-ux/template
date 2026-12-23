require "test_helper"

class MuseMultiIgTest < ActiveSupport::TestCase
  teardown { ENV.delete("META_IG_ACCOUNTS") }

  setup do
    @account = MuseAccount.create!(product_name: "公司 Chloe IG", muse_name: "aespa")
    @day = Date.new(2026, 12, 21)
    rec = lambda do |type, id, payload, at|
      @account.muse_records.create!(record_type: type, external_id: id, title: id, payload: payload.merge("id" => id, "type" => type), received_at: at)
    end
    # 舊格式（沒有 account 的私訊）＝第一個 IG
    rec.call("IG帳號每日數據", "daily-1220", { "account" => "chloechao0527", "date" => "2026-12-20", "followers" => 100 }, Time.zone.parse("2026-12-21 08:00"))
    rec.call("IG私訊", "dm-amy", { "ig_account" => "amy", "first_message_at" => "2026-12-21T10:00:00+08:00", "status" => "已回覆" }, Time.zone.parse("2026-12-21 09:00"))
    # 新格式：兩個 IG
    rec.call("IG帳號每日數據", "chloechao0527_daily_2026-12-21", { "account" => "chloechao0527", "date" => "2026-12-21", "followers" => 101 }, Time.zone.parse("2026-12-22 08:00"))
    rec.call("IG帳號每日數據", "shengting_official_daily_2026-12-21", { "account" => "shengting_official", "date" => "2026-12-21", "followers" => 5000 }, Time.zone.parse("2026-12-22 08:00"))
    rec.call("IG私訊", "chloechao0527_dm_amy", { "account" => "chloechao0527", "ig_account" => "amy", "first_message_at" => "2026-12-21T10:00:00+08:00", "status" => "已回覆" }, Time.zone.parse("2026-12-22 08:00"))
    rec.call("IG私訊", "shengting_official_dm_amy", { "account" => "shengting_official", "ig_account" => "amy", "first_message_at" => "2026-12-21T11:00:00+08:00", "status" => "已回覆" }, Time.zone.parse("2026-12-22 08:00"))
    rec.call("IG私訊", "shengting_official_dm_bob", { "account" => "shengting_official", "ig_account" => "bob", "first_message_at" => "2026-12-21T12:00:00+08:00", "status" => "待回覆" }, Time.zone.parse("2026-12-22 08:00"))
  end

  test "依 account 分出兩個 IG，第一個出現的是主帳號" do
    assert_equal %w[chloechao0527 shengting_official], Muse::IgPerformance.ig_handles(@account)
  end

  test "每個 IG 的每日數據、私訊分開，同一位客人舊 id 和新 id 只算一筆" do
    chloe = Muse::IgPerformance.new(@account, from: @day, to: @day, ig: "chloechao0527")
    company = Muse::IgPerformance.new(@account, from: @day, to: @day, ig: "shengting_official")

    assert_equal 101, chloe.account_days.find { |x| x[:date] == @day }[:data]["followers"]
    assert_equal 5000, company.account_days.find { |x| x[:date] == @day }[:data]["followers"]
    assert_equal %w[amy], chloe.dms.map { |d| d[:handle] }
    assert_equal %w[bob amy], company.dms.map { |d| d[:handle] }
  end

  test "日報標題帶 IG 帳號" do
    text = Muse::DailyReport.new(@account, @day, ig: "shengting_official").text
    assert_includes text, "@shengting_official"
    assert_includes text, "私訊後已下單 0 人（成交率 0.0%）"
  end

  test "帳號先傳的售後歡迎訊息不列進日報" do
    @account.muse_records.create!(record_type: "IG私訊", external_id: "shengting_official_dm_carol", title: "carol",
      payload: { "account" => "shengting_official", "ig_account" => "carol", "intent" => "售後", "started_by" => "account",
                 "first_message_at" => "2026-12-21T13:00:00+08:00", "status" => "已回覆" }, received_at: Time.zone.parse("2026-12-22 08:00"))
    text = Muse::DailyReport.new(@account, @day, ig: "shengting_official").text
    assert_not_includes text, "carol"
    assert_includes text, "【私訊】2 人"
  end

  test "沒送私訊：分清楚昨日無私訊和沒送明細，不寫 0 人" do
    kim = MuseAccount.create!(product_name: "清纖粉", muse_name: "Kim")
    kim.muse_records.create!(record_type: "IG帳號每日數據", external_id: "bodyfit_daily_2026-12-21", title: "d",
      payload: { "account" => "shengting.bodyfit", "date" => "2026-12-21", "followers" => 143,
                 "content" => "抓取 08:10。私訊彙總：詢價 3、吃法 1，未回覆 0。" }, received_at: Time.zone.parse("2026-12-22 08:00"))
    text = Muse::DailyReport.new(kim, @day).text
    assert_includes text, "【私訊】這個帳號沒送私訊明細，私訊成交率算不出來"
    assert_includes text, "Muse 彙總：私訊彙總：詢價 3、吃法 1，未回覆 0"
    assert_not_includes text, "私訊後已下單 0 人"

    kim.muse_records.first.update!(payload: kim.muse_records.first.payload.merge("content" => "抓取 08:10，昨日無私訊"))
    text = Muse::DailyReport.new(kim, @day).text
    assert_includes text, "【私訊】昨日無私訊"
  end

  test "有接 IG 官方私訊的帳號：日報私訊改用官方資料，算得出成交率" do
    conv = IgConversation.create!(account_key: "chloechao0527", conversation_id: "c1", customer_igsid: "111", customer_username: "Gina282189",
                                  last_message_at: Time.zone.parse("2026-12-21 15:00"), awaiting_reply: false)
    conv.ig_messages.create!(message_id: "m1", from_customer: true, text: "請問怎麼吃", sent_at: Time.zone.parse("2026-12-21 14:00"))
    conv.ig_messages.create!(message_id: "m2", from_customer: false, text: "一天兩顆", sent_at: Time.zone.parse("2026-12-21 15:00"))
    other = IgConversation.create!(account_key: "chloechao0527", conversation_id: "c2", customer_igsid: "222", customer_username: "nobody",
                                   last_message_at: Time.zone.parse("2026-12-20 10:00"), awaiting_reply: true)
    other.ig_messages.create!(message_id: "m3", from_customer: true, text: "前一天", sent_at: Time.zone.parse("2026-12-20 10:00"))
    cust = ShoplineCustomer.create!(full_name: "許小姐", instagram_account: "@gina282189", membership_level: "黑卡")
    ShoplineOrder.create!(shopline_customer: cust, order_number: "X1", order_date: Time.zone.parse("2026-12-21 20:00"), total_amount: 3960, payment_status: "已付款")

    # 沒連粉專（沒 page_id，只看得到 App 成員私訊）：官方資料不完整，照舊用 Muse
    ENV["META_IG_ACCOUNTS"] = [{ key: "chloechao0527", ig_user_id: "i", token: "t" }].to_json
    assert_equal :muse, Muse::IgPerformance.new(@account, from: @day, to: @day, ig: "chloechao0527").dm_source

    ENV["META_IG_ACCOUNTS"] = [{ key: "chloechao0527", page_id: "p", ig_user_id: "i", token: "t" }].to_json
    perf = Muse::IgPerformance.new(@account, from: @day, to: @day, ig: "chloechao0527")
    assert_equal :ig_api, perf.dm_source
    assert_equal %w[gina282189], perf.dms.map { |d| d[:handle] }

    text = Muse::DailyReport.new(@account, @day, ig: "chloechao0527").text
    assert_includes text, "【私訊】1 人（客人主動 1・帳號先傳 0・對到會員 1）"
    assert_includes text, "私訊後已下單 1 人（成交率 100.0%）・$3,960"
    assert_not_includes text, "@amy"

    # 連了粉專但官方只有自家帳號（Chloe 測試）的對話：Meta 沒給客人私訊，照舊用 Muse
    IgConversation.create!(account_key: "shengting.bodyfit", conversation_id: "c3", customer_igsid: "333", customer_username: "chloechao0527",
                           last_message_at: Time.zone.parse("2026-12-21 10:00"), awaiting_reply: true)
    ENV["META_IG_ACCOUNTS"] = [{ key: "chloechao0527", page_id: "p", ig_user_id: "i", token: "t" },
                               { key: "shengting.bodyfit", page_id: "p2", ig_user_id: "i2", token: "t2" }].to_json
    assert_equal :muse, Muse::IgPerformance.new(@account, from: @day, to: @day, ig: "shengting.bodyfit").dm_source

    # 公司 IG 沒接官方私訊：照舊用 Muse 送的
    assert_equal :muse, Muse::IgPerformance.new(@account, from: @day, to: @day, ig: "shengting_official").dm_source
  end
end

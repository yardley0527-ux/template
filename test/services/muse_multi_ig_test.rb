require "test_helper"

class MuseMultiIgTest < ActiveSupport::TestCase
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
end

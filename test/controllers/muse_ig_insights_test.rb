# frozen_string_literal: true

require "test_helper"

class MuseIgInsightsTest < ActionDispatch::IntegrationTest
  setup do
    @account = MuseAccount.create!(product_name: "公司 Chloe IG", can_query_members: true)
  end

  def story(key, id, at, reach)
    IgInsightSnapshot.create!(account_key: key, kind: "story", external_id: id, day: Time.zone.parse(at).in_time_zone("Asia/Taipei").to_date,
                              posted_at: Time.zone.parse(at), media_type: "IMAGE", metrics: { "reach" => reach, "views" => reach },
                              fetched_at: Time.zone.parse("2026-12-28 11:00 +0800"))
  end

  test "沒金鑰擋掉；aespa 讀得到一週總覽：帳號彙整、每組限動每一張、貼文" do
    get "/muse/ig_insights"
    assert_response :unauthorized

    travel_to Time.zone.parse("2026-12-28 12:00 +0800") do
      story("chloechao0527", "w1", "2026-12-22 21:00 +0800", 5958)
      story("chloechao0527", "w2", "2026-12-22 21:05 +0800", 4740)
      story("chloechao0527", "w3", "2026-12-27 20:48 +0800", 1380)
      IgInsightSnapshot.create!(account_key: "chloechao0527", kind: "account_day", external_id: "2026-12-27", day: Date.new(2026, 12, 27),
                                metrics: { "reach" => 7000, "followers" => 142_741 }, fetched_at: Time.current)
      IgInsightSnapshot.create!(account_key: "chloechao0527", kind: "media", external_id: "p1", day: Date.new(2026, 12, 26),
                                posted_at: Time.zone.parse("2026-12-26 12:00 +0800"), media_type: "VIDEO", caption: "頭髮是怎麼長出來的",
                                metrics: { "reach" => 19_000, "shares" => 30 }, fetched_at: Time.current)

      get "/muse/ig_insights", params: { day: "2026-12-27" }, headers: { "Authorization" => "Bearer #{@account.webhook_token}" }
      assert_response :ok
      j = response.parsed_body
      assert_equal "2026-12-21", j.dig("week", "from")
      chloe = j["accounts"].find { |a| a["account"] == "chloechao0527" }
      assert_equal "Chloe IG", chloe["name"]
      assert_equal 2, chloe["story_days"]
      assert_equal 5958, chloe["best_first_reach"]
      assert_equal 142_741, chloe["followers"]
      s = j["stories"].find { |x| x["date"] == "2026-12-22" }
      assert_equal 2, s["cards"].size
      assert_equal 80, s["keep_pct"]
      assert_equal 19_000, j["posts"].first["reach"]
      assert j["how_to_read"].present?

      get "/muse/ig_insights", params: { day: "2026-12-27", account: "@shengting.slim" }, headers: { "Authorization" => "Bearer #{@account.webhook_token}" }
      assert_empty response.parsed_body["stories"]
    end
  end
end

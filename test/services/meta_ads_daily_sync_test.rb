require "test_helper"

class MetaAdsDailySyncTest < ActiveSupport::TestCase
  test "存每支廣告每天的數據，重抓覆蓋；廣告週報沒手動填時用自動花費" do
    page = { "data" => [
      { "date_start" => "2026-12-20", "campaign_id" => "c1", "campaign_name" => "1211 發光廣告", "adset_name" => "s", "ad_id" => "a1", "ad_name" => "廣告A",
        "spend" => "1234.5", "impressions" => "1000", "reach" => "800", "clicks" => "50", "inline_link_clicks" => "30",
        "actions" => [{ "action_type" => "link_click", "value" => "30" }] }
    ] }
    ENV["META_AD_ACCOUNT_ID"] = "123"
    2.times { MetaAds::DailySync.call(today: Date.new(2026, 12, 21), fetcher: ->(_url) { page }) }

    assert_equal 1, AdDailyMetric.count
    row = AdDailyMetric.first
    assert_equal [1234.5, 30, 30], [row.spend.to_f, row.link_clicks, row.actions["link_click"]]

    digest = AdsWeekly::Digest.new(Date.new(2026, 12, 20))
    assert_includes digest.send(:meta_lines).first, "$1,235"
  ensure
    ENV.delete("META_AD_ACCOUNT_ID")
  end
end

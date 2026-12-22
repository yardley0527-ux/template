require "test_helper"

class IgInsightsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  teardown { ENV.delete("META_IG_ACCOUNTS") }

  def with_accounts(*keys)
    ENV["META_IG_ACCOUNTS"] = keys.map { |k| { key: k, page_id: "p", ig_user_id: "i", token: "t" } }.to_json
  end

  setup do
    admin_role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "ig_insights@test.com", username: "ig_insights", password: "password123", role: admin_role)
  end

  test "今天區塊：列出今天發的貼文和限動、發布後幾小時的觀看；接了 Meta 但沒發的帳號寫還沒發" do
    travel_to Time.zone.parse("2026-12-22 15:00 +0800") do
      posted = Time.zone.parse("2026-12-22 10:00 +0800")
      IgInsightSnapshot.create!(account_key: "chloechao0527", kind: "media", external_id: "r1", day: Date.new(2026, 12, 22), posted_at: posted,
                                media_type: "Reels", caption: "我真的不誇張", permalink: "https://ig/r1", metrics: { "views" => 8200, "reach" => 6100 }, fetched_at: Time.current)
      IgInsightSnapshot.create!(account_key: "chloechao0527", kind: "story", external_id: "s1", day: Date.new(2026, 12, 22), posted_at: posted + 1.hour,
                                media_type: "IMAGE", metrics: { "views" => 300, "replies" => 2 }, fetched_at: Time.current)
      [[1.1, 1500], [3.0, 4000], [5.0, 7000]].each do |h, v|
        IgInsightPoint.create!(account_key: "chloechao0527", kind: "media", external_id: "r1", posted_at: posted, captured_at: posted + h.hours, metrics: { "views" => v })
      end
      with_accounts("chloechao0527", "shengting_official")
      get ig_insights_path
      assert_response :success
      body = response.body
      assert_includes body, "Reels 1・限動 1"
      assert_includes body, "我真的不誇張"
      assert_includes body, "觀看 8,200"
      assert_includes body, "1 小時 1,500"
      assert_includes body, "3 小時 4,000"
      assert_includes body, "6 小時 7,000"
      assert_includes body, "24 小時 —"
      assert_match(/@shengting_official\s*<span class="igi-none">今天還沒發/, body)
    end
  end

  test "立即更新排背景工作" do
    with_accounts("chloechao0527")
    assert_enqueued_with(job: IgInsightsLiveJob) { post refresh_ig_insights_path }
    assert_redirected_to ig_insights_path
  end

  test "Meta 廣告分頁：列出每支廣告花費和每天花費" do
    day = Time.current.in_time_zone("Asia/Taipei").to_date - 1
    AdDailyMetric.create!(day: day, ad_account_id: "1", campaign_name: "1211 發光廣告", ad_name: "廣告A", ad_id: "a1",
                          spend: 1500, impressions: 2000, link_clicks: 40, actions: { "link_click" => 40 }, fetched_at: Time.current)
    get ig_insights_path(tab: "ads")
    assert_response :ok
    assert_includes response.body, "1211 發光廣告"
    assert_includes response.body, "NT$1,500"
    assert_includes response.body, "連結點擊 40"
  end
end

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

  test "各帳號限動比較：可切到前一天、依觸及佔粉絲排序、發布時間不同步要提醒、標題用 Muse 主題" do
    travel_to Time.zone.parse("2026-12-22 11:00 +0800") do
      day = Date.new(2026, 12, 21)
      muse = MuseAccount.create!(product_name: "薑黃", muse_name: "Winter")
      MuseRecord.create!(muse_account: muse, record_type: "IG限動", external_id: "story-111", title: "薑黃限動 1/2",
                         payload: { "account" => "shengting.slim", "ig_media_id" => "111", "topic" => "客人心得回饋", "posted_at" => "2026-12-21T21:57:00+08:00" }, received_at: Time.current)
      { "shengting.slim" => 416, "shengting.light" => 308 }.each do |k, f|
        IgInsightSnapshot.create!(account_key: k, kind: "account_day", external_id: "2026-12-20", day: day - 1, metrics: { "followers" => f }, fetched_at: Time.current)
      end
      [["shengting.slim", "111", "21:57", 238, 171], ["shengting.slim", "112", "22:19", 147, 109],
       ["shengting.light", "211", "17:12", 62, 49]].each do |k, id, hm, v, r|
        IgInsightSnapshot.create!(account_key: k, kind: "story", external_id: id, day: day, posted_at: Time.zone.parse("2026-12-21 #{hm} +0800"),
                                  media_type: "IMAGE", metrics: { "views" => v, "reach" => r }, fetched_at: Time.current,
                                  image_url: "https://res.cloudinary.com/x/#{id}.jpg")
      end
      get ig_insights_path(day: "2026-12-21")
      assert_response :success
      body = response.body
      assert_includes body, "各帳號限動比較（12/21）"
      assert_includes body, "發布時間沒有同步：最早 17:12、最晚 22:19"
      assert_includes body, "觸及佔粉絲 <strong>41%</strong>"
      assert_includes body, "觸及佔粉絲 <strong>16%</strong>"
      assert body.index("1. 薑黃") < body.index("2. @shengting.light")
      assert_includes body, "最後一張觀看 147（剩 62%）"
      assert_includes body, "客人心得回饋"
      assert_includes body, 'src="https://res.cloudinary.com/x/111.jpg"'
    end
  end

  test "貼文列表：短標題、觀看大字、互動率、超過一般 2 倍標 🔥，可依觀看排序" do
    [["p1", "12/1 20:00", 1000, 800], ["p2", "12/2 20:00", 1200, 900], ["p3", "12/3 20:00", 5000, 4000]].each do |id, t, v, r|
      IgInsightSnapshot.create!(account_key: "chloechao0527", kind: "media", external_id: id, day: Date.new(2026, 12, id[-1].to_i),
                                posted_at: Time.zone.parse("2026-#{t.split.first.tr('/', '-')} #{t.split.last} +0800"), media_type: "Reels",
                                caption: "#{id} 這是一段很長很長的貼文文字" * 5, permalink: "https://ig/#{id}",
                                metrics: { "views" => v, "reach" => r, "likes" => 40, "comments" => 0, "shares" => 0, "saved" => 0 }, fetched_at: Time.current)
    end
    get ig_insights_path(account: "chloechao0527", tab: "media", sort: "views")
    assert_response :success
    body = response.body
    assert_includes body, "一般一則觀看約 <b>1,200</b>"
    assert_includes body, "🔥 一般的 4.2 倍"
    assert_includes body, "互動率 <b>1.0%</b>"
    assert body.index("p3 這是") < body.index("p1 這是"), "依觀看排序，p3 要在最前面"
    assert_includes body, "開 IG ↗"
  end
end

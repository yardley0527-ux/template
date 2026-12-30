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

  def muse_story(account, product, key, id, at, topic:, category:, link_url: nil, text: nil, clicks: :none, reach: nil)
    acc = MuseAccount.find_or_create_by!(product_name: product)
    MuseRecord.create!(muse_account: acc, record_type: "IG限動", external_id: "story-#{id}", title: topic, received_at: Time.current,
                       payload: { "account" => key, "ig_media_id" => id, "topic" => topic, "topic_category" => category,
                                  "posted_at" => at, "link_url" => link_url, "text" => text }.compact)
    return if clicks == :none && reach.nil?

    MuseRecord.create!(muse_account: acc, record_type: "IG貼文數據", external_id: "m-#{id}", received_at: Time.current,
                       payload: { "post_id" => "story-#{id}", "reach" => reach, "views" => reach, "link_clicks" => (clicks == :none ? nil : clicks),
                                  "measured_at" => "2026-12-22T08:00:00+08:00" })
  end

  def meta_story(key, id, at, reach, views: nil, image: nil)
    IgInsightSnapshot.create!(account_key: key, kind: "story", external_id: id, day: Time.zone.parse(at).in_time_zone("Asia/Taipei").to_date,
                              posted_at: Time.zone.parse(at), media_type: "IMAGE", metrics: { "reach" => reach, "views" => views || reach },
                              fetched_at: Time.zone.parse("2026-12-22 11:00 +0800"), image_url: image)
  end

  test "總覽：今天沒資料就顯示最近一天、每個帳號一個今晚動作、連結狀態和縮圖狀態分開標、沒發的帳號用灰字" do
    travel_to Time.zone.parse("2026-12-23 00:30 +0800") do
      with_accounts("shengting.bodyfit", "shengting.slim", "chloechao0527")
      IgInsightSnapshot.create!(account_key: "shengting.bodyfit", kind: "account_day", external_id: "2026-12-21", day: Date.new(2026, 12, 21),
                                metrics: { "followers" => 143 }, fetched_at: Time.current)
      # 清纖粉：沒有價格卡，連結貼在最後一張回饋
      meta_story("shengting.bodyfit", "b1", "2026-12-21 21:26 +0800", 41, image: "https://res.cloudinary.com/x/b1.jpg")
      meta_story("shengting.bodyfit", "b2", "2026-12-21 21:30 +0800", 28)
      muse_story("shengting.bodyfit", "清纖粉", "shengting.bodyfit", "b1", "2026-12-21T21:26:00+08:00", topic: "74 → 68，突破體重停滯期", category: "客人回饋")
      muse_story("shengting.bodyfit", "清纖粉", "shengting.bodyfit", "b2", "2026-12-21T21:30:00+08:00", topic: "買了數十盒", category: "客人回饋",
                 link_url: "https://yardley.tw/x", text: "連結貼紙：全年下殺最低65折", clicks: 2, reach: 28)
      # 薑黃：價格卡刪掉重發；舊的那張確定 0 點擊
      meta_story("shengting.slim", "s1", "2026-12-21 21:57 +0800", 177)
      meta_story("shengting.slim", "s2", "2026-12-21 22:08 +0800", 14)
      meta_story("shengting.slim", "s3", "2026-12-21 22:19 +0800", 113, views: 153)
      muse_story("shengting.slim", "薑黃", "shengting.slim", "s1", "2026-12-21T21:57:00+08:00", topic: "客人心得回饋", category: "客人心得")
      muse_story("shengting.slim", "薑黃", "shengting.slim", "s2", "2026-12-21T22:08:00+08:00", topic: "價格圖卡（舊）", category: "優惠", link_url: "https://yardley.tw/t", clicks: 0, reach: 14)
      muse_story("shengting.slim", "薑黃", "shengting.slim", "s3", "2026-12-21T22:19:00+08:00", topic: "價格圖卡（定稿）", category: "優惠", link_url: "https://yardley.tw/t", text: "連結貼紙：全年最低下殺", clicks: 8, reach: 113)

      get ig_insights_path
      assert_response :success
      body = response.body
      assert_includes body, "今天（12/23（三））還沒抓到限動，先顯示最近有資料的 <strong>12/21（一）</strong>"
      assert_includes body, "今晚最後一張補價格卡＋連結貼紙"
      assert_includes body, "連結貼在第 2 張「買了數十盒」（貼紙：全年下殺最低65折），點擊 2"
      assert_includes body, "先建立清纖粉自己的基準"
      assert_includes body, "照這組結構再發，價格卡一次定稿"
      assert_includes body, "有放連結・0 點擊"
      assert_includes body, "有點擊"
      assert_includes body, "限動已過期，沒存到圖"
      assert_includes body, 'href="#lb-b1"'
      assert_match(/igb-grey">.*Chloe IG.*沒發/m, body)
      assert_includes body, "-32%"
    end
  end

  test "限動分頁：沒有點擊資料、不知道有沒有連結都分開寫；今天的限動沒圖寫尚未取得" do
    travel_to Time.zone.parse("2026-12-22 23:30 +0800") do
      meta_story("shengting.glow", "g1", "2026-12-22 23:00 +0800", 21)
      muse_story("shengting.glow", "穀胱甘肽", "shengting.glow", "g1", "2026-12-22T23:00:00+08:00", topic: "週年慶平均一盒1469元", category: "活動優惠",
                 link_url: "https://yardley.tw/g", reach: 21)
      meta_story("shengting.vitaminbczinc", "v1", "2026-12-22 23:00 +0800", 66)
      get ig_insights_path(tab: "stories")
      body = response.body
      assert_includes body, "有放連結・沒有點擊資料"
      assert_includes body, "尚未取得縮圖"
      get ig_insights_path
      assert_includes response.body, "第 1 張有連結，但沒有點擊數字：請回報連結點擊"
      assert_includes response.body, "Muse 沒回報哪張有連結，點擊也沒有資料"
    end
  end

  test "貼文／Reels：主題＋開頭一句、依分享排序、比同帳號同類型中位數高幾倍" do
    6.times do |i|
      IgInsightSnapshot.create!(account_key: "chloechao0527", kind: "media", external_id: "p#{i}", day: Date.current - i,
                                posted_at: Time.current - i.days, media_type: "Reels", caption: "第#{i}支影片的標題\n這是開頭第一句。後面還有",
                                metrics: { "reach" => 1000, "views" => 1500, "shares" => (i == 5 ? 90 : 10), "saved" => 3, "comments" => 1 }, fetched_at: Time.current)
    end
    get ig_insights_path(tab: "media", account: "chloechao0527", focus: "shares")
    assert_response :success
    body = response.body
    assert body.index("第5支影片") < body.index("第0支影片"), "依分享排序"
    assert_includes body, "高 9.0 倍"
    assert_includes body, "Reels 6 則"
    assert_includes body, "開頭：這是開頭第一句。"
  end

  test "一週總覽：每天有沒有發的格子、每個帳號平均首張觸及、粉絲變化、當週最高的幾組" do
    travel_to Time.zone.parse("2026-12-28 12:00 +0800") do
      meta_story("chloechao0527", "w1", "2026-12-22 21:00 +0800", 5958)
      meta_story("chloechao0527", "w2", "2026-12-22 21:05 +0800", 4740)
      meta_story("chloechao0527", "w3", "2026-12-27 20:48 +0800", 1380)
      meta_story("shengting.slim", "s1", "2026-12-25 21:00 +0800", 300)
      IgInsightSnapshot.create!(account_key: "chloechao0527", kind: "account_day", external_id: "2026-12-22", day: Date.new(2026, 12, 22), metrics: { "reach" => 9000, "followers" => 142_600 }, fetched_at: Time.current)
      IgInsightSnapshot.create!(account_key: "chloechao0527", kind: "account_day", external_id: "2026-12-27", day: Date.new(2026, 12, 27), metrics: { "reach" => 7000, "followers" => 142_741 }, fetched_at: Time.current)

      get ig_insights_path(tab: "week", day: "2026-12-27")
      assert_response :ok
      body = response.body
      assert_includes body, "12/21（一） – 12/27（日）"
      assert_includes body, "每天有沒有發"
      assert_includes body, "沒發"
      assert_includes body, "2 / 7 天"
      assert_includes body, "3,669"      # (5958 + 1380) / 2
      assert_includes body, "16,000"     # 帳號觸及加總
      assert_includes body, "（+141）"
      assert_includes body, "當週首張觸及最高的 3 組"
      assert_includes body, "當週結論"
      assert_match(/igw-cell on best[^>]*>\s*<b>5,958/, body)
      assert_match(/igw-cell on low[^>]*>\s*<b>1,380/, body)
      assert_includes body, "觸及主要靠 Chloe IG"
      assert_includes body, "沒有連結點擊數字"
      assert_includes body, "放連結貼紙"
      assert_includes body, "只發了 1 天：@shengting.slim"
    end
  end

  test "一週總覽：沒接 Meta、也沒發限動的產品，用 Muse 每天的帳號數據列出來" do
    travel_to Time.zone.parse("2026-12-28 12:00 +0800") do
      meta_story("chloechao0527", "w1", "2026-12-22 21:00 +0800", 5958)
      acc = MuseAccount.create!(product_name: "PDRN")
      [["2026-12-21", 1000, 4], ["2026-12-27", 1015, 1]].each do |d, f, r|
        MuseRecord.create!(muse_account: acc, record_type: "IG帳號每日數據", external_id: "daily-pdrn-#{d}", received_at: Time.current,
                           payload: { "account" => "shengting.pdrn", "date" => d, "followers" => f, "account_reach" => r, "bio_link_taps" => 2, "posts_count" => 1 })
      end
      get ig_insights_path(tab: "week", day: "2026-12-27")
      body = response.body
      assert_includes body, "PDRN"
      assert_match(/@shengting\.pdrn<\/span> <span class="muse"/, body)
      assert_includes body, "1,015"
      assert_includes body, "（+15）"
      assert_includes body, "2 則"
      assert_includes body, "整週沒發限動：PDRN"
    end
  end

  test "總覽和一週總覽最上面顯示 aespa 的每日 IG 檢討；沒送就寫還沒收到" do
    travel_to Time.zone.parse("2026-12-30 12:00 +0800") do
      acc = MuseAccount.create!(product_name: "公司 Chloe IG")
      get ig_insights_path(tab: "home", day: "2026-12-29")
      assert_includes response.body, "還沒收到 aespa 的檢討"
      MuseRecord.ingest!(acc, { "type" => "工作紀錄", "id" => "rv1", "date" => "2026-12-30", "room" => "🔥Ｓ專區｜各產品 IG 貼文檢討",
                                "title" => "各產品 IG 貼文檢討", "findings" => "191 篇留言 0", "conclusion" => "問題在發文節奏", "next_steps" => ["益生菌 bio 劑量"] })
      MuseRecord.ingest!(acc, { "type" => "工作紀錄", "id" => "other", "date" => "2026-12-30", "room" => "CRM｜每日破萬客人", "title" => "破萬別的" })
      get ig_insights_path(tab: "home", day: "2026-12-29")
      assert_includes response.body, "問題在發文節奏"
      assert_includes response.body, "益生菌 bio 劑量"
      assert_not_includes response.body, "破萬別的"
      get ig_insights_path(tab: "week", day: "2026-12-30")
      assert_includes response.body, "191 篇留言 0"
    end
  end

  test "aespa 檢討分開送的觸及升降、優先 3 件事、每則怎麼改、互動加強分開顯示" do
    travel_to Time.zone.parse("2026-12-31 12:00 +0800") do
      acc = MuseAccount.create!(product_name: "公司 Chloe IG")
      MuseRecord.ingest!(acc, { "type" => "工作紀錄", "id" => "rv2", "date" => "2026-12-31", "room" => "🔥Ｓ專區｜各產品 IG 貼文檢討",
                                "title" => "12/30 檢討", "findings" => "完整長文",
                                "top3" => ["薑黃第一張改成問句"],
                                "trends" => [{ "account" => "chloechao0527", "name" => "Chloe IG", "metric" => "首張觸及", "last_week" => 2670, "this_week" => 1815, "change_pct" => -32 },
                                             { "account" => "shengting.slim", "metric" => "首張觸及", "change_pct" => 12, "estimated" => true },
                                             { "account" => "shengting.fish", "metric" => "首張觸及", "change_pct" => nil }],
                                "improvements" => [{ "name" => "薑黃", "content" => "12/30 限動第 1 張", "fix" => "改成問句開場" }],
                                "engagement" => [{ "problem" => "沒留言", "name" => "代謝錠", "fix" => "放二選一提問" }] })
      get ig_insights_path(tab: "home", day: "2026-12-30")
      body = response.body
      assert_includes body, "今天最優先的 1 件事"
      assert_includes body, "▼ -32%"
      assert_includes body, "2,670"
      assert_includes body, "▲ +12%"
      assert_includes body, "只作參考"
      assert_includes body, "未回傳"
      assert_includes body, "改成問句開場"
      assert_includes body, "放二選一提問"
      assert_includes body, "aespa 查到的完整內容"
    end
  end

  test "aespa 檢討三塊送成一句一句的文字也顯示；有降的標紅" do
    travel_to Time.zone.parse("2026-12-30 13:00 +0800") do
      acc = MuseAccount.create!(product_name: "公司 Chloe IG")
      MuseRecord.ingest!(acc, { "type" => "工作紀錄", "id" => "rv3", "date" => "2026-12-30", "room" => "🔥Ｓ專區｜各產品 IG 貼文檢討", "title" => "12/29 檢討",
                                "top3" => ["先修 bio"], "trends" => ["代謝錠：首張平均觸及 69，上週 113，週對週 -39%，下滑"],
                                "improvements" => ["薑黃：第一張改用前後對比"], "engagement" => ["點閱：連結貼紙不要只放最後一張"] })
      get ig_insights_path(tab: "home", day: "2026-12-29")
      body = response.body
      assert_includes body, "週對週 -39%"
      assert_includes body, "igar-tr-down"
      assert_includes body, "薑黃：第一張改用前後對比"
      assert_includes body, "<span class=\"igar-tag\">點閱</span>"
    end
  end
end

require "test_helper"

class IgInsightsTest < ActiveSupport::TestCase
  class FakeClient
    def initialize(*) = nil

    def get_path(path, params = {})
      case path
      when "ig1" then { "followers_count" => 1000, "media_count" => 5 }
      when "ig1/insights" then { "data" => [{ "name" => "reach", "total_value" => { "value" => 500 } }, { "name" => "views", "total_value" => { "value" => 900 } }] }
      when "ig1/media" then { "data" => [{ "id" => "m1", "media_product_type" => "REELS", "media_type" => "VIDEO", "timestamp" => "2026-12-20T14:00:00+0000", "permalink" => "https://ig/p/m1", "caption" => "冰晶", "like_count" => 7, "comments_count" => 2 }] }
      when "ig1/stories" then { "data" => [{ "id" => "s1", "media_type" => "IMAGE", "timestamp" => "2026-12-20T14:30:00+0000" }] }
      when "m1/insights" then { "data" => [{ "name" => "reach", "values" => [{ "value" => 300 }] }] }
      when "s1/insights"
        raise IgInbox::Client::Error, "Meta API 400: bad metric" if params[:metric].include?("follows")

        { "data" => [{ "name" => "reach", "values" => [{ "value" => 120 }] }, { "name" => "replies", "values" => [{ "value" => 3 }] }] }
      end
    end
  end

  test "存帳號每日（台灣日）、Reels、限動；限動指標不支援時改用基本組" do
    account = IgInbox::Client::Account.new(key: "chloechao0527", page_id: "p1", ig_user_id: "ig1", token: "t")
    IgInbox::Insights.call(accounts: [account], today: Date.new(2026, 12, 21), client_class: FakeClient)

    day = IgInsightSnapshot.find_by!(kind: "account_day", external_id: "2026-12-20")
    assert_equal 500, day.m(:reach)
    assert_equal 1000, day.m(:followers)
    assert_nil IgInsightSnapshot.find_by!(external_id: "2026-12-19").m(:followers)

    reel = IgInsightSnapshot.find_by!(kind: "media", external_id: "m1")
    assert_equal ["Reels", Date.new(2026, 12, 20), 300, 7], [reel.media_type, reel.day, reel.m(:reach), reel.m(:likes)]

    story = IgInsightSnapshot.find_by!(kind: "story", external_id: "s1")
    assert_equal [Date.new(2026, 12, 20), 120, 3], [story.day, story.m(:reach), story.m(:replies)]
  end

  test "沒連粉專的 IG（系統用戶權杖）：私訊走 IG 帳號本身" do
    with_page = IgInbox::Client.new(IgInbox::Client::Account.new(key: "a", page_id: "p1", ig_user_id: "ig1", token: "t"))
    no_page = IgInbox::Client.new(IgInbox::Client::Account.new(key: "b", page_id: "", ig_user_id: "ig2", token: "t"))
    assert_equal "p1", with_page.send(:node)
    assert_equal "ig2", no_page.send(:node)
  end

  class LiveClient
    CALLS = []

    def initialize(*) = nil

    def get_path(path, params = {})
      CALLS << path
      case path
      when "ig1/media" then { "data" => [
        { "id" => "new1", "media_product_type" => "FEED", "media_type" => "IMAGE", "timestamp" => "2026-12-22T02:00:00+0000", "permalink" => "https://ig/p/new1", "caption" => "今天的貼文" },
        { "id" => "old1", "media_product_type" => "FEED", "media_type" => "IMAGE", "timestamp" => "2026-12-10T02:00:00+0000" }
      ] }
      when "ig1/stories" then { "data" => [] }
      when "new1/insights" then { "data" => [{ "name" => "views", "values" => [{ "value" => @views || 100 }] }] }
      else raise "不該呼叫 #{path}"
      end
    end
  end

  test "live 模式：不抓帳號每日、只抓 48 小時內的貼文，每次抓存一筆成效歷程（5 分鐘內重抓改寫上一筆）" do
    LiveClient::CALLS.clear
    account = IgInbox::Client::Account.new(key: "chloechao0527", page_id: "p1", ig_user_id: "ig1", token: "t")
    t0 = Time.zone.parse("2026-12-22T03:00:00+0000")
    IgInbox::Insights.call(accounts: [account], client_class: LiveClient, live: true, now: t0)

    assert_not_includes LiveClient::CALLS, "ig1/insights"
    assert_not_includes LiveClient::CALLS, "old1/insights"
    assert_nil IgInsightSnapshot.find_by(external_id: "old1")
    assert_equal 100, IgInsightSnapshot.find_by!(external_id: "new1").m(:views)
    assert_equal 1, IgInsightPoint.where(external_id: "new1").count

    IgInbox::Insights.call(accounts: [account], client_class: LiveClient, live: true, now: t0 + 2.minutes)
    assert_equal 1, IgInsightPoint.where(external_id: "new1").count
    IgInbox::Insights.call(accounts: [account], client_class: LiveClient, live: true, now: t0 + 1.hour)
    points = IgInsightPoint.where(external_id: "new1").order(:captured_at)
    assert_equal 2, points.count
    assert_in_delta 2.0, points.last.hours_after_post, 0.01
  end

  class ImageClient < FakeClient
    def get_path(path, params = {})
      return { "data" => [{ "id" => "s9", "media_type" => "VIDEO", "timestamp" => "2026-12-20T14:30:00+0000",
                            "media_url" => "https://cdn/v.mp4", "thumbnail_url" => "https://cdn/thumb.jpg" }] } if path == "ig1/stories"
      return { "data" => [] } if path == "ig1/media"
      return { "data" => [{ "name" => "reach", "values" => [{ "value" => 10 }] }] } if path == "s9/insights"

      super
    end
  end

  test "限動縮圖：影片用 thumbnail_url 轉存一次，之後不再重傳" do
    account = IgInbox::Client::Account.new(key: "shengting.slim", page_id: "p1", ig_user_id: "ig1", token: "t")
    uploads = []
    original = IgInbox::Insights.method(:upload_image)
    IgInbox::Insights.define_singleton_method(:upload_image) { |src, id| uploads << [src, id]; "https://res.cloudinary.com/x/#{id}.jpg" }
    begin
      2.times { IgInbox::Insights.call(accounts: [account], client_class: ImageClient, live: true, now: Time.zone.parse("2026-12-20T15:00:00+0000")) }
    ensure
      IgInbox::Insights.define_singleton_method(:upload_image, original)
    end
    assert_equal [["https://cdn/thumb.jpg", "ig_insights/shengting.slim/s9"]], uploads
    assert_equal "https://res.cloudinary.com/x/ig_insights/shengting.slim/s9.jpg", IgInsightSnapshot.find_by!(external_id: "s9").image_url
  end
end

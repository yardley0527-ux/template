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
end

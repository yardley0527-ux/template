require "test_helper"

class IgWeekSummaryTest < ActiveSupport::TestCase
  S = IgInsights::StoryBoard
  def set(key, reaches)
    cards = reaches.each_with_index.map { |r, i| S::Card.new(id: "#{key}#{i}", index: i + 1, reach: r) }
    S::Set.new(key: key, product: "P", followers: 100_000, cards: cards, source_note: "Meta")
  end

  test "連續往下、張數少留得住、Reels 倍數、導流帳號、斷發" do
    days = (Date.new(2026, 12, 21)..Date.new(2026, 12, 27)).to_a
    a = { 1 => [5958, 4000, 3000, 2500, 2000, 1800, 1700], 2 => [2033, 1500, 1500, 1500, 1525], 3 => [5314, 4500, 3986],
          4 => [3732, 3800, 3900, 4000, 4292], 5 => [2984, 2500, 2200, 2100, 1880], 6 => [1380, 1200, 1100, 966] }
    sets = days.each_with_index.to_h { |d, i| [d, [(set("chloe", a[i]) if a[i]), (set("prod", [60, 50]) if i.zero?), (set("off", [200, 150]) if i.between?(2, 5))].compact] }
    rows = [
      { key: "chloe", product: "公司 Chloe IG", story_days: 6, avg_first: 3567, clicks: nil, media: 2, media_reach: 19_605, reach: 163_529, website_clicks: 222, follower_change: 85 },
      { key: "off", product: "公司 Chloe IG", story_days: 4, avg_first: 200, clicks: 26, media: 8, media_reach: 5645, reach: 12_323, website_clicks: 740, follower_change: 18 },
      { key: "prod", product: "薑黃", story_days: 1, avg_first: 60, clicks: 10, media: 0, reach: nil, website_clicks: nil },
      { key: "zero", product: "益生菌", story_days: 0, avg_first: nil, clicks: nil, media: 0, reach: 3, website_clicks: 0 }
    ]
    r = IgInsights::WeekSummary.new(rows: rows, sets: sets, days: days, ads: { days: 0 }).call
    text = ([r.headline] + r.findings + r.actions).join("\n")
    assert_includes r.headline, "觸及主要靠 公司 Chloe IG（@chloe）"
    assert_includes text, "從 12/24 起連續 3 天往下：5,314 → 3,732 → 2,984 → 1,380"
    assert_includes text, "6 張以上的 1 組"
    assert_includes text, "一組控制在 3～5 張"
    assert_includes text, "是限動首張的 2.7 倍"
    assert_includes text, "公司 Chloe IG（@off） 最會導流"
    assert_includes text, "只發了 1 天：薑黃"
    assert_includes text, "益生菌 整週沒發，決定要不要經營"
    assert_includes text, "其他帳號有點擊的：公司 Chloe IG（@off） 26 次、薑黃 10 次"
    assert_includes r.actions.first, "放連結貼紙"
  end
end

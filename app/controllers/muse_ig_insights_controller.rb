# frozen_string_literal: true

# aespa 讀 IG 官方成效（公開端點，用 Muse 金鑰）：GET <網域>/muse/ig_insights?day=YYYY-MM-DD&account=chloechao0527
# 跟 CRM「IG 官方成效 → 一週總覽」同一份資料：選定那天往回 7 天，每個帳號的彙整、每天每組限動的每一張、貼文／Reels、廣告花費、自動結論。
# day 不給＝最近一個有限動的日期；account 不給＝全部帳號。
class MuseIgInsightsController < ActionController::Base
  include MuseTokenAuth
  skip_forgery_protection
  before_action :require_muse_account!

  TZ = "Asia/Taipei"

  def show
    today = Time.current.in_time_zone(TZ).to_date
    picked = (Date.iso8601(params[:day].to_s) rescue nil)
    day = picked && picked.between?(today - 60, today) ? picked : IgInsights::StoryBoard.default_day(today)
    products = IgInsights::StoryBoard.new(day: day).products
    account = params[:account].to_s.delete_prefix("@").presence
    w = IgInsights::Week.new(day: day, account: account, products: products).call
    name = ->(k) { products[k].presence || "@#{k}" }

    render json: {
      ok: true,
      day: day.iso8601,
      week: { from: w[:days].first.iso8601, to: w[:days].last.iso8601 },
      fetched_at: IgInsightSnapshot.maximum(:fetched_at)&.in_time_zone(TZ)&.iso8601,
      summary: w[:summary] && { headline: w[:summary].headline, findings: w[:summary].findings, actions: w[:summary].actions, caveats: w[:summary].caveats },
      accounts: w[:rows].map do |r|
        { account: r[:key], name: r[:product], source: r[:source] || "Meta", story_days: r[:story_days], story_cards: r[:cards],
          avg_first_reach: r[:avg_first], best_first_reach: r[:best_first], avg_keep_pct: r[:avg_keep], link_clicks: r[:clicks],
          posts: r[:media], posts_reach: r[:media_reach], muse_posts_count: r[:muse_posts],
          account_reach_7d: r[:reach], website_clicks: r[:website_clicks], followers: r[:followers], follower_change: r[:follower_change] }
      end,
      stories: w[:sets].flat_map do |d, sets|
        sets.map do |s|
          { date: d.iso8601, account: s.key, name: name.(s.key), followers: s.followers, cards_count: s.cards.size,
            first_reach: s.first&.reach, keep_pct: s.keep_pct, reach_pct_of_followers: s.reach_pct, link_clicks: s.clicks,
            cards: s.cards.map do |c|
              { index: c.index, posted_at: c.posted_at&.in_time_zone(TZ)&.iso8601, topic: c.topic, role: c.role, reach: c.reach, views: c.views,
                has_link: c.has_link, link_text: c.link_text, link_clicks: c.link_clicks, permalink: c.permalink }
            end }
        end
      end,
      posts: w[:media].flat_map do |k, list|
        list.sort_by(&:posted_at).map do |m|
          { account: k, name: name.(k), posted_at: m.posted_at&.in_time_zone(TZ)&.iso8601, media_type: m.media_type, permalink: m.permalink,
            caption: m.caption.to_s.truncate(200), reach: m.m(:reach), views: m.m(:views), likes: m.m(:likes), comments: m.m(:comments),
            shares: m.m(:shares), saved: m.m(:saved) }
        end
      end,
      ads: w[:ads],
      how_to_read: "跟 CRM「IG 官方成效 → 一週總覽」同一份資料。accounts 是 7 天彙整（source=Muse 的帳號沒接 Meta，觸及／粉絲用你送的 IG帳號每日數據補）；stories 是每天每個帳號那組限動的每一張；first_reach＝首張觸及、keep_pct＝末張÷首張；帳號觸及和粉絲 Meta 會晚一天。day 參數可以查過去 60 天內任一天（往回 7 天）。"
    }
  end
end

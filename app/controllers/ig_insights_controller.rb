# IG 官方成效：Meta Graph API 每天抓的帳號／貼文／限動數據（IgInbox::Insights），跟 Muse 送的帳號每日數據並排比對。
class IgInsightsController < ApplicationController
  PER_PAGE = 50
  TABS = { "days" => "帳號每日", "stories" => "限動", "media" => "貼文／Reels", "ads" => "Meta 廣告" }.freeze
  AD_RANGES = { "7" => 7, "14" => 14, "30" => 30 }.freeze

  # 貼文／限動列表的排序
  SORTS = { "new" => "最新", "views" => "觀看最多", "saved" => "收藏最多", "rate" => "互動率最高" }.freeze

  TZ = "Asia/Taipei"
  MILESTONES = [1, 3, 6, 24].freeze

  def index
    load_today
    @keys = IgInsightSnapshot.distinct.order(:account_key).pluck(:account_key)
    @key = params[:account].presence_in(@keys) || @keys.first
    @tab = params[:tab].presence_in(TABS.keys) || "days"
    return load_ads if @tab == "ads"
    return unless @key

    kind = { "days" => "account_day", "stories" => "story", "media" => "media" }[@tab]
    scope = IgInsightSnapshot.where(account_key: @key, kind: kind)
    @sort = @tab == "days" ? "new" : (params[:sort].presence_in(SORTS.keys) || "new")
    scope = sorted(scope, @sort)
    unless @tab == "days"
      views = IgInsightSnapshot.where(account_key: @key, kind: kind).pluck(Arel.sql("(metrics->>'views')::bigint")).compact.sort
      @median_views = views.empty? ? nil : views[views.size / 2]
      @max_views = views.max
    end
    @total = scope.count
    @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @rows = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a
    @last_fetched = IgInsightSnapshot.where(account_key: @key).maximum(:fetched_at)

    if @tab == "days"
      days = @rows.map { |r| r.day.iso8601 }
      @muse_days = MuseRecord.where(record_type: Muse::IgPerformance::DAILY_TYPE)
                             .where("payload->>'account' = ? AND payload->>'date' IN (?)", @key, days.presence || [""])
                             .order(:received_at).to_a.index_by { |r| r.payload["date"] }
    else
      ids = @rows.map(&:external_id)
      @muse_titles = MuseRecord.where(record_type: Muse::IgPerformance::CONTENT_TYPES.keys)
                               .where("payload->>'ig_media_id' IN (?)", ids.presence || [""])
                               .to_a.to_h { |r| [r.payload["ig_media_id"], r.title.presence || r.payload["topic"]] }
    end
  end

  # 互動率＝（讚＋留言＋分享＋收藏）÷ 觸及；限動用 total_interactions ÷ 觸及
  RATE_SQL = "(COALESCE((metrics->>'likes')::numeric,0) + COALESCE((metrics->>'comments')::numeric,0) + COALESCE((metrics->>'shares')::numeric,0) + " \
             "COALESCE((metrics->>'saved')::numeric,0)) / NULLIF((metrics->>'reach')::numeric,0)"

  def self.rate(r)
    reach = r.m(:reach).to_f
    return nil unless reach.positive?

    parts = r.kind == "story" ? [r.m(:total_interactions)] : [r.m(:likes), r.m(:comments), r.m(:shares), r.m(:saved)]
    parts.sum(&:to_f) / reach
  end

  # 「立即更新」：背景抓今天的貼文／限動成效，大約半分鐘
  def refresh
    if IgInbox::Client.accounts.empty?
      redirect_to ig_insights_path, alert: "還沒設定 META_IG_ACCOUNTS"
    else
      IgInsightsLiveJob.perform_later
      redirect_to ig_insights_path(account: params[:account], tab: params[:tab]), notice: "已開始更新今天的成效，約半分鐘後重新整理頁面"
    end
  end

  # 發布後 h 小時的數字：挑抓取時間最接近 h 小時的那筆（每小時抓一次，誤差 ±1 小時內才算）
  def self.milestone(points, hours)
    tolerance = [1.0, hours * 0.25].max
    points.select { |p| (h = p.hours_after_post) && (h - hours).abs <= tolerance }
          .min_by { |p| (p.hours_after_post - hours).abs }
  end

  private

  def sorted(scope, sort)
    case sort
    when "views" then scope.order(Arel.sql("(metrics->>'views')::bigint DESC NULLS LAST"), posted_at: :desc)
    when "saved" then scope.order(Arel.sql("(metrics->>'saved')::bigint DESC NULLS LAST"), posted_at: :desc)
    when "rate" then scope.order(Arel.sql("#{RATE_SQL} DESC NULLS LAST"), posted_at: :desc)
    else scope.order(day: :desc, posted_at: :desc)
    end
  end

  # 選定那天（台灣時間，預設今天；?day=2026-12-21 看前幾天）每個帳號發了什麼＋成效歷程；接了 Meta 但沒發的帳號也列出來
  def load_today
    @today = Time.current.in_time_zone(TZ).to_date
    picked = (Date.iso8601(params[:day].to_s) rescue nil)
    @day = picked && picked.between?(@today - 60, @today) ? picked : @today
    keys = (IgInbox::Client.accounts.map(&:key) + IgInsightSnapshot.distinct.pluck(:account_key)).uniq.sort
    items = IgInsightSnapshot.where(kind: %w[media story], day: @day).order(:posted_at).to_a
    points = IgInsightPoint.where(external_id: items.map(&:external_id)).order(:captured_at).to_a.group_by(&:external_id)
    @item_titles = muse_titles(items.map(&:external_id))
    @products = muse_products
    @today_accounts = keys.map do |key|
      mine = items.select { |i| i.account_key == key }
      { key: key, items: mine.map { |i| { snap: i, points: points[i.external_id] || [] } },
        reels: mine.count { |i| i.kind == "media" && i.media_type == "Reels" },
        posts: mine.count { |i| i.kind == "media" && i.media_type != "Reels" },
        stories: mine.count { |i| i.kind == "story" } }
    end
    @compare = build_compare(items)
    @muse_only = muse_only_products(keys)
    @live_run = SyncRun.where(source: "ig_insights_live").order(:id).last
  end

  # 各帳號比較（限動）：發布時間、第一張觀看／觸及、觸及佔粉絲、最後一張還剩多少觀看；依觸及佔粉絲排序
  def build_compare(items)
    stories = items.select { |i| i.kind == "story" }
    return [] if stories.empty?

    followers = IgInsightSnapshot.where(kind: "account_day", account_key: stories.map(&:account_key).uniq)
                                 .where("day <= ?", @day).order(:day).to_a
                                 .group_by(&:account_key).transform_values { |rs| rs.reverse.find { |r| r.m(:followers) }&.m(:followers) }
    rows = stories.group_by(&:account_key).map do |key, list|
      list = list.sort_by { |i| i.posted_at || Time.at(0) }
      first, last = list.first, list.last
      top_reach = list.filter_map { |i| i.m(:reach) }.max
      fans = followers[key]
      { key: key, product: @products[key], count: list.size,
        first_at: first.posted_at, last_at: last.posted_at,
        first_views: first.m(:views), first_reach: first.m(:reach), top_reach: top_reach,
        last_views: last.m(:views), followers: fans,
        reach_pct: fans.to_i.positive? && top_reach ? (top_reach * 100.0 / fans).round : nil,
        keep_pct: first.m(:views).to_i.positive? && last.m(:views) ? (last.m(:views) * 100.0 / first.m(:views)).round : nil }
    end
    rows.sort_by { |r| [-(r[:reach_pct] || -1), -(r[:top_reach] || 0)] }
  end

  # IG 帳號 → Muse 產品名（Muse 送的內容 payload.account）
  def muse_products
    MuseRecord.where(record_type: Muse::IgPerformance::CONTENT_TYPES.keys)
              .where("payload->>'account' IS NOT NULL")
              .distinct.pluck(Arel.sql("payload->>'account'"), :muse_account_id)
              .then { |pairs| names = MuseAccount.where(id: pairs.map(&:last)).pluck(:id, :product_name).to_h; pairs.to_h { |acc, id| [acc, names[id]] } }
  end

  # 這天 Muse 有送限動、但還沒接 Meta 官方數據的產品帳號
  def muse_only_products(keys)
    MuseRecord.where(record_type: Muse::IgPerformance::CONTENT_TYPES.keys)
              .where("(payload->>'posted_at')::date = ?", @day)
              .where("payload->>'account' NOT IN (?)", keys.presence || [""])
              .joins("JOIN muse_accounts ON muse_accounts.id = muse_records.muse_account_id")
              .distinct.pluck("muse_accounts.product_name").compact.sort
  rescue ActiveRecord::StatementInvalid
    []
  end

  # Meta 的 media id → Muse 標的主題（例：客人回饋 1/3・體重變輕）
  def muse_titles(ids)
    return {} if ids.empty?

    MuseRecord.where(record_type: Muse::IgPerformance::CONTENT_TYPES.keys)
              .where("payload->>'ig_media_id' IN (?)", ids)
              .to_a.to_h { |r| [r.payload["ig_media_id"], r.payload["topic"].presence || r.title] }
  end

  # Meta 廣告：最近 N 天（到昨天）每支廣告的加總＋每天花費
  def load_ads
    @ad_days = AD_RANGES[params[:range]] || 7
    yesterday = Time.current.in_time_zone("Asia/Taipei").to_date - 1
    range = (yesterday - @ad_days + 1)..yesterday
    scope = AdDailyMetric.where(day: range)
    @ad_range = range
    @ad_last_fetched = AdDailyMetric.maximum(:fetched_at)
    @ad_total = { spend: scope.sum(:spend).to_f, impressions: scope.sum(:impressions), clicks: scope.sum(:link_clicks) }
    @ad_rows = scope.group(:campaign_name, :ad_name)
                    .pluck(:campaign_name, :ad_name, Arel.sql("SUM(spend)"), Arel.sql("SUM(impressions)"), Arel.sql("SUM(link_clicks)"), Arel.sql("MAX(day)"))
                    .map { |c, a, sp, im, lc, last| { campaign: c, ad: a, spend: sp.to_f, impressions: im, link_clicks: lc, last_day: last } }
    actions = scope.pluck(:campaign_name, :ad_name, :actions).group_by { |c, a, _| [c, a] }
                   .transform_values { |list| list.each_with_object(Hash.new(0)) { |(_, _, h), acc| h.each { |k, v| acc[k] += v } } }
    @ad_rows.each { |r| r[:actions] = actions[[r[:campaign], r[:ad]]] || {} }
    @ad_rows.sort_by! { |r| -r[:spend] }
    @ad_daily = scope.group(:day).sum(:spend).sort.reverse
  end
end

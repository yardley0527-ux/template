# IG 官方成效：Meta Graph API 抓的帳號／貼文／限動數據（IgInbox::Insights）＋ Muse 回報（主題、連結貼紙、連結點擊）。
# 總覽先回答「今晚要發什麼」：哪個開場值得再試、哪張真的有人點、每個帳號今晚怎麼改（IgInsights::StoryBoard）。
class IgInsightsController < ApplicationController
  PER_PAGE = 50
  TABS = { "home" => "總覽", "week" => "一週總覽", "stories" => "限動", "media" => "貼文／Reels", "days" => "帳號每日", "ads" => "Meta 廣告" }.freeze
  AD_RANGES = { "7" => 7, "14" => 14, "30" => 30 }.freeze
  # 貼文／Reels 的重點指標（排序＋強調那一欄），觀看一律保留
  FOCUS = { "reach" => "觸及", "shares" => "分享", "saved" => "收藏", "comments" => "留言", "new" => "最新" }.freeze
  COMPARE_DAYS = 90
  COMPARE_MIN = 5
  TZ = "Asia/Taipei"

  def index
    @today = Time.current.in_time_zone(TZ).to_date
    @tab = params[:tab].presence_in(TABS.keys) || "home"
    picked = (Date.iso8601(params[:day].to_s) rescue nil)
    @day = picked && picked.between?(@today - 60, @today) ? picked : IgInsights::StoryBoard.default_day(@today)
    @fallback_day = picked.nil? && @day != @today
    @live_run = SyncRun.where(source: "ig_insights_live").order(:id).last
    @last_fetched = IgInsightSnapshot.maximum(:fetched_at)

    all_board = IgInsights::StoryBoard.new(day: @day)
    @products = all_board.products
    @keys = (IgInsightSnapshot.distinct.pluck(:account_key) + all_board.sets.map(&:key)).uniq
                                                                             .sort_by { |k| [@products[k] ? 0 : 1, @products[k].to_s, k] }
    @account = params[:account].presence_in(@keys)

    case @tab
    when "home", "stories" then load_board
    when "week" then load_week
    when "media" then load_media
    when "days" then load_days
    when "ads" then load_ads
    end
  end

  # 「立即更新」：背景抓今天的貼文／限動成效，大約半分鐘
  def refresh
    if IgInbox::Client.accounts.empty?
      redirect_to ig_insights_path, alert: "還沒設定 META_IG_ACCOUNTS"
    else
      IgInsightsLiveJob.perform_later
      redirect_to ig_insights_path(params.permit(:tab, :day, :account).to_h), notice: "已開始更新今天的成效，約半分鐘後重新整理頁面"
    end
  end

  # 產生今晚的專屬連結：一組（帳號＋日期）可以有整組共用連結，或每張導購卡各一條（utm_content=cardN）
  def links
    day = (Date.iso8601(params[:link_day].to_s) rescue nil) || Time.current.in_time_zone(TZ).to_date
    key = params[:account_key].to_s
    cards = params[:cards].to_s.scan(/\d+/).map(&:to_i).select { |n| n.between?(1, 20) }.uniq
    back = { tab: "home", day: params[:day].presence, account: params[:account].presence, anchor: "links" }.compact
    return redirect_to(ig_insights_path(back), alert: "請選帳號") if key.blank?

    saved = (cards.presence || [nil]).map do |n|
      link = IgStoryLink.find_or_initialize_by(account_key: key, day: day, card_index: n)
      link.assign_attributes(target_url: params[:target_url].to_s.strip, user: current_user)
      link.save ? link : (return redirect_to(ig_insights_path(back), alert: link.errors.full_messages.to_sentence))
    end
    redirect_to ig_insights_path(back), notice: "已產生 #{saved.size} 條連結，複製貼到 IG 連結貼紙"
  end

  def self.rate(r)
    reach = r.m(:reach).to_f
    return nil unless reach.positive?

    parts = r.kind == "story" ? [r.m(:total_interactions)] : [r.m(:likes), r.m(:comments), r.m(:shares), r.m(:saved)]
    parts.sum(&:to_f) / reach
  end

  private

  def load_board
    @board = IgInsights::StoryBoard.new(day: @day, keys: @account ? [@account] : nil)
    @sets = @board.sets
    @actions = @board.actions
    posted_keys = @sets.map(&:key)
    @not_posted = (IgInbox::Client.accounts.map(&:key) + IgInsightSnapshot.distinct.pluck(:account_key)).uniq - posted_keys
    @not_posted &= [@account] if @account
    @open = params[:open].presence
    @orders_open = params[:orders].presence
    @results = @board.results
    @link_day = @today
    @links = IgStoryLink.where(day: @link_day).order(:account_key, :card_index).to_a
    @link_targets = link_targets
  end

  # 每個帳號預設的商品頁：上次產生的專屬連結，沒有就用 Muse 最近回報的連結貼紙網址
  def link_targets
    muse = MuseRecord.where(record_type: IgInsights::StoryBoard::CONTENT).where("payload->>'link_url' LIKE 'https://%'")
                     .order(received_at: :desc).limit(300).pluck(Arel.sql("payload->>'account'"), Arel.sql("payload->>'link_url'"))
                     .each_with_object({}) { |(k, u), h| h[k] ||= u.sub(/\?.*\z/, "") }
    own = IgStoryLink.order(:updated_at).pluck(:account_key, :target_url).to_h
    muse.merge(own)
  end

  def load_media
    @account ||= @keys.include?("chloechao0527") ? "chloechao0527" : @keys.first
    @focus = params[:focus].presence_in(FOCUS.keys) || "reach"
    scope = IgInsightSnapshot.where(account_key: @account, kind: "media")
    scope = @focus == "new" ? scope.order(posted_at: :desc) : scope.order(Arel.sql("(metrics->>'#{@focus}')::bigint DESC NULLS LAST"), posted_at: :desc)
    @total = scope.count
    @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @rows = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a
    @muse_titles = MuseRecord.where(record_type: Muse::IgPerformance::CONTENT_TYPES.keys)
                             .where("payload->>'ig_media_id' IN (?)", @rows.map(&:external_id).presence || [""])
                             .to_a.to_h { |r| [r.payload["ig_media_id"], r.payload["topic"].presence || r.title] }
    # 比平常：同帳號、同類型（Reels／貼文）近 90 天的中位數；少於 5 則不比
    since = Time.current - COMPARE_DAYS.days
    pool = IgInsightSnapshot.where(account_key: @account, kind: "media").where("posted_at >= ?", since).to_a.group_by { |r| r.media_type == "Reels" ? "Reels" : "貼文" }
    @medians = pool.transform_values do |rs|
      next nil if rs.size < COMPARE_MIN

      %w[reach views shares saved comments].to_h { |k| [k, median(rs.filter_map { |r| r.m(k) })] }.merge("count" => rs.size)
    end
  end

  def load_days
    @account ||= @keys.first
    scope = IgInsightSnapshot.where(account_key: @account, kind: "account_day").order(day: :desc)
    @total = scope.count
    @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @rows = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a
    days = @rows.map { |r| r.day.iso8601 }
    @muse_days = MuseRecord.where(record_type: Muse::IgPerformance::DAILY_TYPE)
                           .where("payload->>'account' = ? AND payload->>'date' IN (?)", @account, days.presence || [""])
                           .order(:received_at).to_a.index_by { |r| r.payload["date"] }
  end

  # 一週總覽：選定那天往回 7 天，每個帳號發了幾天限動、首張觸及、留存、連結點擊、貼文／Reels、帳號觸及、粉絲變化，加上每天發布格子和當週最好的幾組
  def load_week
    @week_days = ((@day - 6)..@day).to_a
    keys = @account ? [@account] : nil
    @week_sets = @week_days.to_h { |d| [d, IgInsights::StoryBoard.new(day: d, keys: keys).sets] }
    from = Time.find_zone(TZ).local(@week_days.first.year, @week_days.first.month, @week_days.first.day)
    to = Time.find_zone(TZ).local(@day.year, @day.month, @day.day) + 1.day
    acct_days = IgInsightSnapshot.where(kind: "account_day", day: @week_days.first..@day)
    media = IgInsightSnapshot.where(kind: "media").where(posted_at: from...to)
    if @account
      acct_days = acct_days.where(account_key: @account)
      media = media.where(account_key: @account)
    end
    acct_days = acct_days.to_a.group_by(&:account_key)
    media = media.to_a.group_by(&:account_key)
    # Muse 每天送的「IG帳號每日數據」：沒接 Meta 的帳號用它補觸及、主頁連結點擊、粉絲、發文數
    muse_days = MuseRecord.where(record_type: Muse::IgPerformance::DAILY_TYPE)
                          .where("payload->>'date' BETWEEN ? AND ?", @week_days.first.iso8601, @day.iso8601)
                          .where("payload->>'account' IS NOT NULL").order(:received_at).to_a
    muse_days = muse_days.select { |r| r.payload["account"] == @account } if @account
    muse_days = muse_days.group_by { |r| r.payload["account"] }.transform_values { |rs| rs.index_by { |r| r.payload["date"] }.values }

    week_keys = (@week_sets.values.flatten.map(&:key) + acct_days.keys + media.keys + muse_days.keys).uniq
    @week_rows = week_keys.map do |k|
      sets = @week_sets.values.flatten.select { |x| x.key == k }
      firsts = sets.filter_map { |x| x.first&.reach }
      keeps = sets.filter_map(&:keep_pct)
      clicks = sets.filter_map(&:clicks)
      days = acct_days[k].to_a.sort_by(&:day)
      fol = days.filter_map { |r| r.m(:followers) }
      ms = media[k].to_a
      mu = muse_days[k].to_a.sort_by { |r| r.payload["date"] }
      from_muse = days.empty? && mu.any?
      if from_muse
        mfol = mu.filter_map { |r| r.payload["followers"] }
        fol = mfol
      end
      sum_muse = ->(field) { mu.filter_map { |r| r.payload[field] }.then { |v| v.empty? ? nil : v.sum } }
      { key: k, source: (from_muse ? "Muse" : nil), muse_posts: (from_muse ? sum_muse.("posts_count") : nil), product: @products[k].presence || "@#{k}", story_days: sets.size, cards: sets.sum { |x| x.cards.size },
        avg_first: firsts.empty? ? nil : (firsts.sum.to_f / firsts.size).round, best_first: firsts.max,
        avg_keep: keeps.empty? ? nil : (keeps.sum.to_f / keeps.size).round, clicks: clicks.empty? ? nil : clicks.sum,
        media: ms.size, media_reach: ms.filter_map { |r| r.m(:reach) }.then { |v| v.empty? ? nil : v.sum },
        reach: from_muse ? sum_muse.("account_reach") : days.filter_map { |r| r.m(:reach) }.then { |v| v.empty? ? nil : v.sum },
        website_clicks: from_muse ? sum_muse.("bio_link_taps") : days.filter_map { |r| r.m(:website_clicks) }.then { |v| v.empty? ? nil : v.sum },
        followers: fol.last, follower_change: fol.size >= 2 ? fol.last - fol.first : nil }
    end
    @week_rows.sort_by! { |r| [-r[:story_days], -(r[:avg_first] || -1), r[:key]] }
    @week_best = @week_sets.flat_map { |d, list| list.select { |x| x.first&.reach }.map { |x| [d, x] } }
                           .sort_by { |_, x| -x.first.reach }.first(5)
    ads = AdDailyMetric.where(day: @week_days.first..@day)
    @week_ads = { spend: ads.sum(:spend).to_f, impressions: ads.sum(:impressions), clicks: ads.sum(:link_clicks), days: ads.distinct.count(:day) }
    @week_summary = IgInsights::WeekSummary.new(rows: @week_rows, sets: @week_sets, days: @week_days, ads: @week_ads).call
  end

  def median(vals)
    vals = vals.sort
    vals.empty? ? nil : vals[vals.size / 2]
  end

  # Meta 廣告：最近 N 天（到昨天）每支廣告的加總＋每天花費
  def load_ads
    @ad_days = AD_RANGES[params[:range]] || 7
    yesterday = Time.current.in_time_zone(TZ).to_date - 1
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

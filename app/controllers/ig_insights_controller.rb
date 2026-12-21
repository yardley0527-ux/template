# IG 官方成效：Meta Graph API 每天抓的帳號／貼文／限動數據（IgInbox::Insights），跟 Muse 送的帳號每日數據並排比對。
class IgInsightsController < ApplicationController
  PER_PAGE = 50
  TABS = { "days" => "帳號每日", "stories" => "限動", "media" => "貼文／Reels" }.freeze

  TZ = "Asia/Taipei"
  MILESTONES = [1, 3, 6, 24].freeze

  def index
    load_today
    @keys = IgInsightSnapshot.distinct.order(:account_key).pluck(:account_key)
    @key = params[:account].presence_in(@keys) || @keys.first
    @tab = params[:tab].presence_in(TABS.keys) || "days"
    return unless @key

    kind = { "days" => "account_day", "stories" => "story", "media" => "media" }[@tab]
    scope = IgInsightSnapshot.where(account_key: @key, kind: kind).order(day: :desc, posted_at: :desc)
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

  # 今天（台灣時間）每個帳號發了什麼＋成效歷程；接了 Meta 但今天還沒發的帳號也列出來
  def load_today
    @today = Time.current.in_time_zone(TZ).to_date
    keys = (IgInbox::Client.accounts.map(&:key) + IgInsightSnapshot.distinct.pluck(:account_key)).uniq.sort
    items = IgInsightSnapshot.where(kind: %w[media story], day: @today).order(:posted_at).to_a
    points = IgInsightPoint.where(external_id: items.map(&:external_id)).order(:captured_at).to_a.group_by(&:external_id)
    @today_accounts = keys.map do |key|
      mine = items.select { |i| i.account_key == key }
      { key: key, items: mine.map { |i| { snap: i, points: points[i.external_id] || [] } },
        reels: mine.count { |i| i.kind == "media" && i.media_type == "Reels" },
        posts: mine.count { |i| i.kind == "media" && i.media_type != "Reels" },
        stories: mine.count { |i| i.kind == "story" } }
    end
    @live_run = SyncRun.where(source: "ig_insights_live").order(:id).last
  end
end

# frozen_string_literal: true

module IgInbox
  # 每天抓 IG 官方成效數據存 ig_insight_snapshots（需要 Page token 有 instagram_manage_insights）：
  # - 帳號每日：最近 DAYS 天（台北日界），IG 前幾天的數字會再調整所以每天重抓覆蓋
  # - 貼文／Reels：最近 MEDIA_LIMIT 則的累計數據（每天更新到最新）
  # - 限動：目前還在的限動（IG 只保留 24 小時，之後就抓不到，所以要每天抓）
  # 跟 Muse 送的 ①–④ 並排比對用；不打 AI。
  # live: true（每小時＋「立即更新」）：只抓最近 LIVE_HOURS 小時發的貼文和目前的限動，不抓帳號每日，API 次數少。
  # 每次抓到的貼文／限動數字另存一筆 ig_insight_points（發布 POINT_DAYS 天內的），看發布後幾小時的成長。
  class Insights
    TZ = "Asia/Taipei"
    DAYS = 3
    MEDIA_LIMIT = 25
    ACCOUNT_METRICS = %w[reach views profile_views website_clicks total_interactions likes comments shares saves accounts_engaged].freeze
    MEDIA_METRICS = %w[reach views saved shares total_interactions likes comments].freeze
    MEDIA_FALLBACK = %w[reach saved shares total_interactions].freeze
    STORY_METRICS = %w[reach views replies shares total_interactions navigation follows profile_visits].freeze
    STORY_FALLBACK = %w[reach views replies shares total_interactions navigation].freeze
    LIVE_HOURS = 48
    LIVE_MEDIA_LIMIT = 10
    POINT_DAYS = 7
    POINT_MIN_GAP = 5.minutes

    def self.call(**opts) = new(**opts).call

    def initialize(accounts: Client.accounts, today: Time.current.in_time_zone(TZ).to_date, client_class: Client, live: false, now: Time.current)
      @accounts = accounts
      @client_class = client_class
      @today = today
      @live = live
      @now = now
    end

    def call
      @accounts.each_with_object({}) do |account, result|
        client = @client_class.new(account)
        days = @live ? nil : fetch_days(account, client)
        result[account.key] = { days: days, media: fetch_media(account, client), stories: fetch_stories(account, client) }.compact
      rescue Client::Error => e
        result[account.key] = { error: e.message }
      end
    end

    private

    def fetch_days(account, client)
      followers = client.get_path(account.ig_user_id, fields: "followers_count,media_count")
      (1..DAYS).count do |i|
        day = @today - i
        from = Time.find_zone(TZ).local(day.year, day.month, day.day)
        body = client.get_path("#{account.ig_user_id}/insights", metric: ACCOUNT_METRICS.join(","), period: "day",
                                                                  metric_type: "total_value", since: from.to_i, until: (from + 1.day).to_i)
        metrics = Array(body["data"]).to_h { |d| [d["name"], d.dig("total_value", "value")] }
        # 粉絲數只有「現在」：記在昨天那筆（抓取時間在 metrics.followers_at）
        metrics.merge!("followers" => followers["followers_count"], "followers_at" => Time.current.iso8601) if i == 1
        old = IgInsightSnapshot.find_by(account_key: account.key, kind: "account_day", external_id: day.iso8601)
        metrics = old.metrics.slice("followers", "followers_at").merge(metrics) if old && i > 1
        save(account, "account_day", day.iso8601, day: day, metrics: metrics)
      end
    end

    def fetch_media(account, client)
      body = client.get_path("#{account.ig_user_id}/media", fields: "id,caption,media_type,media_product_type,timestamp,permalink,like_count,comments_count",
                                                            limit: @live ? LIVE_MEDIA_LIMIT : MEDIA_LIMIT)
      list = Array(body["data"])
      list = list.select { |m| (t = Time.zone.parse(m["timestamp"].to_s)) && t > @now - LIVE_HOURS.hours } if @live
      list.count do |m|
        metrics = insights(client, m["id"], MEDIA_METRICS, MEDIA_FALLBACK)
        metrics["likes"] ||= m["like_count"]
        metrics["comments"] ||= m["comments_count"]
        type = m["media_product_type"] == "REELS" ? "Reels" : m["media_type"]
        save_media(account, "media", m, type, metrics)
      end
    end

    def fetch_stories(account, client)
      body = client.get_path("#{account.ig_user_id}/stories", fields: "id,media_type,timestamp,permalink,caption")
      Array(body["data"]).count do |m|
        save_media(account, "story", m, m["media_type"], insights(client, m["id"], STORY_METRICS, STORY_FALLBACK))
      end
    end

    # 有些指標某些格式不支援（舊貼文、相簿等）：整組失敗就改用基本組，再失敗就只留貼文本身的數字
    def insights(client, id, metrics, fallback)
      [metrics, fallback].each do |set|
        body = client.get_path("#{id}/insights", metric: set.join(","))
        return Array(body["data"]).to_h { |d| [d["name"], d.dig("values", 0, "value") || d.dig("total_value", "value")] }
      rescue Client::Error
        next
      end
      {}
    end

    def save_media(account, kind, m, type, metrics)
      posted = Time.zone.parse(m["timestamp"].to_s)
      save(account, kind, m["id"], day: posted.in_time_zone(TZ).to_date, posted_at: posted, media_type: type,
                                   permalink: m["permalink"], caption: m["caption"].to_s.truncate(500), metrics: metrics)
      record_point(account, kind, m["id"], posted, metrics)
    end

    # 成效歷程：發布 POINT_DAYS 天內才記；離上一筆不到 POINT_MIN_GAP（連按「立即更新」）就改寫上一筆，不多存
    def record_point(account, kind, external_id, posted, metrics)
      return if posted.nil? || posted < @now - POINT_DAYS.days || metrics.blank?

      last = IgInsightPoint.where(account_key: account.key, external_id: external_id).order(:captured_at).last
      if last && last.captured_at > @now - POINT_MIN_GAP
        last.update!(metrics: metrics, captured_at: @now)
      else
        IgInsightPoint.create!(account_key: account.key, kind: kind, external_id: external_id, posted_at: posted, captured_at: @now, metrics: metrics)
      end
    end

    def save(account, kind, external_id, **attrs)
      row = IgInsightSnapshot.find_or_initialize_by(account_key: account.key, kind: kind, external_id: external_id)
      row.update!(**attrs, fetched_at: @now)
      true
    end
  end
end

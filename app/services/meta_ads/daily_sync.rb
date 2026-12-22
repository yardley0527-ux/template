# frozen_string_literal: true

require "net/http"

module MetaAds
  # 每天抓 Meta 廣告數據（廣告層級、按天）存 ad_daily_metrics；Meta 的歸因會往回補，所以每次重抓最近 DAYS 天覆蓋。
  # 需要 ENV：META_ADS_TOKEN（系統用戶權杖，含 ads_read，廣告帳號只開「查看成效」）、META_AD_ACCOUNT_ID（不含 act_）。
  # 只讀，不會改任何廣告。日期用廣告帳號的時區（台灣）。
  class DailySync
    class Error < StandardError; end

    DAYS = 7
    FIELDS = %w[campaign_id campaign_name adset_name ad_id ad_name spend impressions reach clicks inline_link_clicks actions].freeze

    def self.configured? = ENV["META_ADS_TOKEN"].present? && ENV["META_AD_ACCOUNT_ID"].present?
    def self.call(**opts) = new(**opts).call

    def initialize(days: DAYS, today: Time.current.in_time_zone("Asia/Taipei").to_date, fetcher: nil)
      @days = days
      @today = today
      @fetcher = fetcher || method(:http_get)
      @account = ENV["META_AD_ACCOUNT_ID"].to_s.delete_prefix("act_")
    end

    def call
      since = @today - @days
      params = { level: "ad", time_increment: 1, limit: 500, fields: FIELDS.join(","),
                 time_range: { since: since.iso8601, until: (@today - 1).iso8601 }.to_json }
      url = "https://graph.facebook.com/#{IgInbox::Client.version}/act_#{@account}/insights?#{URI.encode_www_form(params)}"
      rows = 0
      while url
        body = @fetcher.call(url)
        Array(body["data"]).each { |r| save(r) && rows += 1 }
        url = body.dig("paging", "next")
      end
      { days: "#{since}..#{@today - 1}", rows: rows }
    end

    private

    def save(r)
      row = AdDailyMetric.find_or_initialize_by(ad_id: r["ad_id"].to_s, day: Date.parse(r["date_start"]))
      row.update!(ad_account_id: @account, campaign_id: r["campaign_id"], campaign_name: r["campaign_name"],
                  adset_name: r["adset_name"], ad_name: r["ad_name"], spend: r["spend"].to_d,
                  impressions: r["impressions"].to_i, reach: r["reach"].to_i, clicks: r["clicks"].to_i,
                  link_clicks: r["inline_link_clicks"].to_i,
                  actions: Array(r["actions"]).to_h { |a| [a["action_type"], a["value"].to_i] }, fetched_at: Time.current)
    end

    def http_get(url)
      uri = URI(url)
      uri.query = [uri.query, URI.encode_www_form(access_token: ENV.fetch("META_ADS_TOKEN"))].compact.join("&") unless uri.query.to_s.include?("access_token=")
      res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 15, read_timeout: 90) { |h| h.get(uri.request_uri) }
      body = JSON.parse(res.body.presence || "{}")
      raise Error, "Meta API #{res.code}: #{body.dig('error', 'message') || res.body.to_s.truncate(200)}" unless res.code == "200"

      body
    end
  end
end

# frozen_string_literal: true

module IgInsights
  # 從 GA4 抓購買事件的 transactionId（＝SHOPLINE 訂單號，不含 #）和那次工作階段的來源／UTM，
  # 存到 ig_order_sources，讓 CRM 訂單能反查是哪個帳號、哪組限動、第幾張帶來的。
  #
  # 歸因規則（CRM 原本沒有歸因規則，這裡採用的）：
  # - 用 GA4「工作階段」來源：購買那次工作階段從哪裡進站；那次是直接進站時，GA4 會沿用之前最後一次非直接來源。
  # - 同一筆訂單 GA4 有多列時，取營收最高那列；同額取追得最細的（第 N 張 > 整組 > 帳號 > IG > 其他）。
  # - 一筆訂單只存一個來源，所以合計時同一張訂單只算一次。
  # GA4 有處理延遲（剛下單的幾小時可能是 (not set)），每次重抓最近幾天、覆蓋舊值。
  class OrderSourceSync
    API = "https://analyticsdata.googleapis.com/v1beta/properties/%s:runReport"
    DIMENSIONS = %w[transactionId sessionSource sessionMedium sessionCampaignName sessionManualAdContent].freeze
    RANK = %w[card set account ig other unknown].freeze
    SYNC_SOURCE = "ig_order_sources"

    def self.call(**args) = new(**args).call

    def initialize(start_date: Date.current - 3, end_date: Date.current, client: Seo::GoogleApiClient.new, now: Time.current)
      @start_date = start_date
      @end_date = end_date
      @client = client
      @now = now
    end

    def call
      run = SyncRun.create!(source: SYNC_SOURCE, started_at: @now)
      rows = fetch
      saved = save(rows)
      run.update!(status: "success", finished_at: Time.current, meta: { "from" => @start_date.iso8601, "to" => @end_date.iso8601, "orders" => saved })
      saved
    rescue StandardError => e
      run&.update!(status: "failed", finished_at: Time.current, error_messages: ["#{e.class}: #{e.message}"])
      raise
    end

    def self.synced_at = SyncRun.where(source: SYNC_SOURCE, status: "success").maximum(:started_at)

    def self.accounts
      (IgInsightSnapshot.distinct.pluck(:account_key) + IgStoryLink.distinct.pluck(:account_key) +
        MuseRecord.where(record_type: Muse::IgPerformance::CONTENT_TYPES.keys).distinct.pluck(Arel.sql("payload->>'account'"))).compact.uniq
    end

    private

    def fetch
      body = {
        dateRanges: [{ startDate: @start_date.iso8601, endDate: @end_date.iso8601 }],
        dimensions: DIMENSIONS.map { |n| { name: n } },
        metrics: [{ name: "purchaseRevenue" }],
        dimensionFilter: { notExpression: { filter: { fieldName: "transactionId", inListFilter: { values: ["", "(not set)"] } } } },
        limit: 10_000
      }
      res = @client.post_json(format(API, Seo::Sites::GA4_PROPERTY), body)
      Array(res["rows"]).map do |row|
        d = row["dimensionValues"].map { |v| v["value"] }
        { order_number: IgOrderSource.key(d[0]), source: d[1], medium: d[2], campaign: d[3], content: d[4],
          revenue: row["metricValues"][0]["value"].to_f.round(2) }
      end
    end

    def save(rows)
      accounts = self.class.accounts
      rows.group_by { |r| r[:order_number] }.each do |number, list|
        list.each { |r| r[:cls] = IgOrderSource.classify(source: r[:source], medium: r[:medium], campaign: r[:campaign], content: r[:content], accounts: accounts) }
        best = list.max_by { |r| [r[:revenue], -RANK.index(r[:cls][:level])] }
        rec = IgOrderSource.find_or_initialize_by(order_number: number)
        rec.assign_attributes(ga_source: best[:source], ga_medium: best[:medium], ga_campaign: best[:campaign], ga_content: best[:content],
                              ga_revenue: best[:revenue], ga_rows: list.size, fetched_at: @now,
                              level: best[:cls][:level], account_key: best[:cls][:account_key], day: best[:cls][:day], card_index: best[:cls][:card_index])
        rec.save!
      end.size
    end
  end
end

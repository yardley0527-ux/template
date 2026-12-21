# IG 官方成效：Meta Graph API 每天抓的帳號／貼文／限動數據（IgInbox::Insights），跟 Muse 送的帳號每日數據並排比對。
class IgInsightsController < ApplicationController
  PER_PAGE = 50
  TABS = { "days" => "帳號每日", "stories" => "限動", "media" => "貼文／Reels" }.freeze

  def index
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
end

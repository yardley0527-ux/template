# frozen_string_literal: true

# IG 官方成效「今天」：抓最近 48 小時的貼文／Reels 和目前的限動成效（IgInbox::Insights live 模式）。
# 每小時由 ig_inbox:sync 跑；/ig_insights 的「立即更新」也是排這個。
class IgInsightsLiveJob < ApplicationJob
  queue_as :default

  def perform
    return if SyncRun.where(source: "ig_insights_live", status: "running").where("started_at > ?", 10.minutes.ago).exists?

    run = SyncRun.create!(source: "ig_insights_live", started_at: Time.current)
    result = IgInbox::Insights.call(live: true)
    errors = result.filter_map { |key, r| "#{key}: #{r[:error]}" if r[:error] }
    run.update!(status: errors.empty? ? "success" : "partial", finished_at: Time.current, meta: result, error_messages: errors)
  rescue StandardError => e
    run&.update!(status: "failed", finished_at: Time.current, error_messages: ["#{e.class}: #{e.message}"])
    raise
  end
end

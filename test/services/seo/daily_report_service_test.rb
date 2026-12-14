# frozen_string_literal: true

require "test_helper"

module Seo
  class DailyReportServiceTest < ActiveSupport::TestCase
    class FakeSearchConsole
      attr_reader :start_date

      def sync_daily!(start_date:, **)
        @start_date = start_date
        (0..13).each do |i|
          date = Date.new(2026, 10, 17) - i
          SeoDailyMetric.create!(site: "yardley", date: date, clicks: i < 7 ? 50 : 100, impressions: 1000, ctr: 0.05, position: 8.0)
        end
      end

      def latest_date(site) = site == "yardley" ? Date.new(2026, 10, 17) : nil
      def movers(*, **) = { "queries" => { "drops" => [], "gains" => [] }, "pages" => { "drops" => [], "gains" => [] } }
      def topics(*, **) = { "aio" => [], "rising" => [] }
    end

    class BrokenHealthCheck
      def call(_site) = raise("boom")
    end

    class FakeAnalytics
      def sync_daily!(**) = {}
      def latest_date(_site) = nil
    end

    class NoArticles
      def call = []
    end

    class OkHealthCheck
      def call(_site) = [{ "check" => "ssl", "label" => "SSL", "url" => "u", "level" => "ok", "detail" => nil }]
    end

    test "產生摘要並記 SyncRun" do
      report = DailyReportService.call(date: Date.new(2026, 10, 20), search_console: FakeSearchConsole.new, health_check: OkHealthCheck.new, article_review: NoArticles.new, analytics: FakeAnalytics.new)

      assert_equal "success", report.status
      summary = report.site_data("yardley")["summary"]
      assert_equal 350, summary["clicks"]
      assert_equal 700, summary.dig("previous", "clicks")
      assert_equal(-50.0, summary["clicks_change_pct"])
      assert_equal "success", SyncRun.latest_for("seo_daily").status
    end

    test "歷史不足一年時一次回補 16 個月，夠了就只重抓最近 10 天" do
      gsc = FakeSearchConsole.new
      DailyReportService.call(date: Date.new(2026, 10, 20), search_console: gsc, health_check: OkHealthCheck.new, article_review: NoArticles.new, analytics: FakeAnalytics.new)
      assert_equal Date.new(2026, 10, 20) - 480, gsc.start_date

      SeoDailyMetric.create!(site: "shengtingbio", date: Date.new(2025, 6, 1), clicks: 1, impressions: 1, ctr: 1, position: 1)
      gsc = FakeSearchConsole.new
      DailyReportService.call(date: Date.new(2026, 10, 21), search_console: gsc, health_check: OkHealthCheck.new, article_review: NoArticles.new, analytics: FakeAnalytics.new)
      assert_equal Date.new(2026, 10, 21) - 10, gsc.start_date
    end

    test "健康檢查壞掉時 GSC 部分照樣寫入，狀態 partial" do
      report = DailyReportService.call(date: Date.new(2026, 10, 20), search_console: FakeSearchConsole.new, health_check: BrokenHealthCheck.new, article_review: NoArticles.new, analytics: FakeAnalytics.new)

      assert_equal "partial", report.status
      assert report.site_data("yardley")["summary"].present?
      assert_match "boom", report.error_message
    end

    test "同一天重跑只更新數據，保留手寫重點與 LINE 已發紀錄" do
      date = Date.new(2026, 10, 20)
      SeoReport.create!(report_date: date, status: "success",
                        data: { "sites" => {}, "manual_ai" => { "highlights" => ["手寫"] }, "line_sent_at" => "2026-10-20T10:00:00+08:00" })

      report = DailyReportService.call(date: date, search_console: FakeSearchConsole.new, health_check: OkHealthCheck.new, article_review: NoArticles.new, analytics: FakeAnalytics.new)

      assert_equal ["手寫"], report.data.dig("manual_ai", "highlights")
      assert_equal "2026-10-20T10:00:00+08:00", report.data["line_sent_at"]
      assert report.site_data("yardley")["summary"].present?
    end
  end
end

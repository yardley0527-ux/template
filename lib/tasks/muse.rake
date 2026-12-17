# frozen_string_literal: true

namespace :muse do
  desc "發 Muse IG 日報到 LINE（預設昨天；seo:daily 每天 10:00 會自動跑）。DATE=2026-12-17 FORCE=1"
  task daily_report: :environment do
    day = ENV["DATE"].present? ? Date.parse(ENV["DATE"]) : nil
    result = day ? Muse::DailyReportDigest.call(day, force: ENV["FORCE"].present?) : Muse::DailyReportDigest.call(force: ENV["FORCE"].present?)
    puts "[muse:daily_report] #{result.inspect}"
  end
end

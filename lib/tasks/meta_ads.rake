# frozen_string_literal: true

namespace :meta_ads do
  desc "抓 Meta 廣告每日數據（廣告層級）存 ad_daily_metrics；DAYS=30 往回補（預設 7）。seo:daily 每天 10:00 會自動跑"
  task sync: :environment do
    abort "META_ADS_TOKEN／META_AD_ACCOUNT_ID 未設定" unless MetaAds::DailySync.configured?

    puts MetaAds::DailySync.call(days: (ENV["DAYS"].presence || MetaAds::DailySync::DAYS).to_i).inspect
  end
end

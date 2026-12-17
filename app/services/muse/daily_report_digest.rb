# frozen_string_literal: true

module Muse
  # Muse IG 日報自動推 LINE：每天台灣 10:00 由 Render Cron「seo-daily」（rake seo:daily）順便發前一天的日報，
  # 給勾選「Muse IG 日報」（muse_daily_report）的群組。Muse 08:30 送數據，10:00 發時資料已經進來。
  # 每個帳號每天只發一次（LineDigestDelivery topic muse_daily_report:<帳號 id>）；
  # 手動補發：bundle exec rake muse:daily_report [DATE=2026-12-17] [FORCE=1]
  class DailyReportDigest
    TOPIC = "muse_daily_report"
    TZ = "Asia/Taipei"

    def self.topic_for(account) = "#{TOPIC}:#{account.id}"

    # 有送 IG 數據的帳號都發；回傳 { 帳號名稱 => 發送群組數 }
    def self.call(day = Time.current.in_time_zone(TZ).to_date - 1, force: false)
      ids = MuseRecord.where(record_type: IgPerformance.ig_types).distinct.pluck(:muse_account_id)
      MuseAccount.where(id: ids).to_h { |account| [account.product_name, deliver(account, day, force: force)] }
    end

    # 回傳發送的群組數；沒設定 LINE、沒有訂閱群組、已發過都回 0
    def self.deliver(account, day, force: false, line: LineBot::Client.new)
      return 0 unless LineBot::Client.configured?

      groups = LineBotGroup.subscribed_to(TOPIC).to_a
      return 0 if groups.empty?

      LineDigestDelivery.deliver_once(topic_for(account), day, force: force) do
        texts = LineBot::Client.pack(DailyReport.new(account, day).sections)
        groups.each { |g| line.push_texts(g.group_id, texts) }
        groups.size
      end
    end
  end
end

# frozen_string_literal: true

# 一週總覽的資料：選定那天往回 7 天，每個帳號發了幾天限動、首張觸及、留存、連結點擊、貼文／Reels、帳號觸及、粉絲變化，
# 加上每天每個帳號的限動組、當週最好的幾組、廣告花費、自動結論。IG 官方成效頁和給 aespa 的 /muse/ig_insights 共用。
module IgInsights
  class Week
    TZ = "Asia/Taipei"

    def initialize(day:, account: nil, products: nil)
      @day = day
      @account = account
      @products = products || IgInsights::StoryBoard.new(day: day).products
    end

    def call
      @week_days = ((@day - 6)..@day).to_a
      keys = @account ? [@account] : nil
      @week_sets = @week_days.to_h { |d| [d, IgInsights::StoryBoard.new(day: d, keys: keys).sets] }
      from = Time.find_zone(TZ).local(@week_days.first.year, @week_days.first.month, @week_days.first.day)
      to = Time.find_zone(TZ).local(@day.year, @day.month, @day.day) + 1.day
      acct_days = IgInsightSnapshot.where(kind: "account_day", day: @week_days.first..@day)
      media = IgInsightSnapshot.where(kind: "media").where(posted_at: from...to)
      if @account
        acct_days = acct_days.where(account_key: @account)
        media = media.where(account_key: @account)
      end
      acct_days = acct_days.to_a.group_by(&:account_key)
      media = media.to_a.group_by(&:account_key)
      # Muse 每天送的「IG帳號每日數據」：沒接 Meta 的帳號用它補觸及、主頁連結點擊、粉絲、發文數
      muse_days = MuseRecord.where(record_type: Muse::IgPerformance::DAILY_TYPE)
                            .where("payload->>'date' BETWEEN ? AND ?", @week_days.first.iso8601, @day.iso8601)
                            .where("payload->>'account' IS NOT NULL").order(:received_at).to_a
      muse_days = muse_days.select { |r| r.payload["account"] == @account } if @account
      muse_days = muse_days.group_by { |r| r.payload["account"] }.transform_values { |rs| rs.index_by { |r| r.payload["date"] }.values }

      week_keys = (@week_sets.values.flatten.map(&:key) + acct_days.keys + media.keys + muse_days.keys).uniq
      @week_rows = week_keys.map do |k|
        sets = @week_sets.values.flatten.select { |x| x.key == k }
        firsts = sets.filter_map { |x| x.first&.reach }
        keeps = sets.filter_map(&:keep_pct)
        clicks = sets.filter_map(&:clicks)
        days = acct_days[k].to_a.sort_by(&:day)
        fol = days.filter_map { |r| r.m(:followers) }
        ms = media[k].to_a
        mu = muse_days[k].to_a.sort_by { |r| r.payload["date"] }
        from_muse = days.empty? && mu.any?
        if from_muse
          mfol = mu.filter_map { |r| r.payload["followers"] }
          fol = mfol
        end
        sum_muse = ->(field) { mu.filter_map { |r| r.payload[field] }.then { |v| v.empty? ? nil : v.sum } }
        { key: k, source: (from_muse ? "Muse" : nil), muse_posts: (from_muse ? sum_muse.("posts_count") : nil), product: @products[k].presence || "@#{k}", story_days: sets.size, cards: sets.sum { |x| x.cards.size },
          avg_first: firsts.empty? ? nil : (firsts.sum.to_f / firsts.size).round, best_first: firsts.max,
          avg_keep: keeps.empty? ? nil : (keeps.sum.to_f / keeps.size).round, clicks: clicks.empty? ? nil : clicks.sum,
          media: ms.size, media_reach: ms.filter_map { |r| r.m(:reach) }.then { |v| v.empty? ? nil : v.sum },
          reach: from_muse ? sum_muse.("account_reach") : days.filter_map { |r| r.m(:reach) }.then { |v| v.empty? ? nil : v.sum },
          website_clicks: from_muse ? sum_muse.("bio_link_taps") : days.filter_map { |r| r.m(:website_clicks) }.then { |v| v.empty? ? nil : v.sum },
          followers: fol.last, follower_change: fol.size >= 2 ? fol.last - fol.first : nil }
      end
      @week_rows.sort_by! { |r| [-r[:story_days], -(r[:avg_first] || -1), r[:key]] }
      @week_best = @week_sets.flat_map { |d, list| list.select { |x| x.first&.reach }.map { |x| [d, x] } }
                             .sort_by { |_, x| -x.first.reach }.first(5)
      ads = AdDailyMetric.where(day: @week_days.first..@day)
      @week_ads = { spend: ads.sum(:spend).to_f, impressions: ads.sum(:impressions), clicks: ads.sum(:link_clicks), days: ads.distinct.count(:day) }
      @week_summary = IgInsights::WeekSummary.new(rows: @week_rows, sets: @week_sets, days: @week_days, ads: @week_ads).call
      { days: @week_days, sets: @week_sets, rows: @week_rows, best: @week_best, ads: @week_ads, summary: @week_summary, media: media }
    end
  end
end

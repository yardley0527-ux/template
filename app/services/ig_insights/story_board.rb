# frozen_string_literal: true

module IgInsights
  # IG 官方成效首頁用：把某一天每個產品帳號的限動整理成「一組」（依發布順序），
  # 合併 Meta 官方數字（ig_insight_snapshots）和 Muse 回報（主題、連結貼紙、連結點擊、縮圖），
  # 再依規則給每個帳號一個「今晚怎麼改」。不打 AI，規則都寫在 #action_for。
  class StoryBoard
    TZ = "Asia/Taipei"
    CONTENT = "IG限動"
    METRICS = Muse::IgPerformance::METRICS_TYPE
    DAILY = Muse::IgPerformance::DAILY_TYPE
    HISTORY_DAYS = 14
    STORY_LIFETIME = 24.hours

    ROLE = {
      "回饋" => %w[客人心得 客人回饋 客人見證],
      "介紹" => %w[產品教育 成分介紹 生活知識],
      "價格" => %w[優惠 活動優惠]
    }.freeze
    VIDEO_HINT = /影片|示範|實拍|開箱|vlog|reels?/i

    Card = Struct.new(:id, :index, :posted_at, :topic, :role, :reach, :views, :source, :measured_at,
                      :image_url, :permalink, :has_link, :link_known, :link_text, :link_clicks, keyword_init: true) do
      def link_state
        return :unknown unless link_known
        return :none unless has_link
        return :no_data if link_clicks.nil?

        link_clicks.zero? ? :zero : :clicked
      end

      def ctr = link_clicks && reach.to_i.positive? ? link_clicks * 100.0 / reach : nil
      def video? = topic.to_s.match?(VIDEO_HINT)
    end

    Set = Struct.new(:key, :product, :followers, :cards, :source_note, keyword_init: true) do
      def first = cards.first
      def last = cards.last
      def link_cards = cards.select(&:has_link)
      def price_cards = cards.select { |c| c.role == "價格" }
      def roles_known? = cards.all?(&:role)
      def clicks = cards.filter_map(&:link_clicks).then { |v| v.empty? ? nil : v.sum }
      def reach_pct = followers.to_i.positive? && first&.reach ? (first.reach * 100.0 / followers).round : nil
      def keep_pct = first&.reach.to_i.positive? && last&.reach ? (last.reach * 100.0 / first.reach).round : nil
    end

    Action = Struct.new(:key, :product, :title, :how, :why, :judge, :card_ids, keyword_init: true)

    attr_reader :day, :now

    def initialize(day:, now: Time.current, keys: nil)
      @day = day
      @now = now
      @keys = keys
    end

    # 選了哪天：有指定就用；沒指定時今天有限動就今天，沒有就最近一個有限動的日期
    def self.default_day(today)
      return today if story_dates.include?(today)

      story_dates.select { |d| d <= today }.max || today
    end

    def self.story_dates
      meta = IgInsightSnapshot.where(kind: "story").distinct.pluck(:day)
      muse = MuseRecord.where(record_type: CONTENT).pluck(Arel.sql("DISTINCT (payload->>'posted_at')")).filter_map { |t| parse_time(t)&.in_time_zone(TZ)&.to_date }
      (meta + muse).uniq
    end

    def self.parse_time(v) = v.present? ? (Time.zone.parse(v.to_s) rescue nil) : nil

    def sets
      @sets ||= sets_on(@day).then { |list| @keys ? list.select { |s| @keys.include?(s.key) } : list }
                                .sort_by { |s| [-(s.first&.reach || -1), s.key] }
    end

    def actions = @actions ||= sets.map { |s| with_orders(s, action_for(s)) }

    # 每組限動的下單結果（可歸因訂單／發文後 24 小時同商品銷售），見 OrderResults
    def results = @results ||= OrderResults.new(day: @day, now: @now)

    # 同帳號前 HISTORY_DAYS 天的限動組（看開頭有沒有可比素材、建立自己的基準）
    def history(key)
      @history ||= {}
      @history[key] ||= ((@day - HISTORY_DAYS)...@day).filter_map do |d|
        sets_on(d).find { |s| s.key == key }&.then { |s| s.cards.any? ? [d, s] : nil }
      end
    end

    # 同帳號歷史裡，開頭觸及最高、而且開頭類型跟這次不一樣的那組（只看有數字的）
    def comparable(set)
      return nil unless set.first&.reach

      history(set.key).select { |_, s| s.first&.reach }.max_by { |_, s| s.first.reach }
    end

    def baseline_first_reach(key)
      vals = history(key).filter_map { |_, s| s.first&.reach }.sort
      vals.empty? ? nil : vals[vals.size / 2]
    end

    def accounts_without_meta
      sets.reject { |s| s.source_note.include?("Meta") }.map(&:product)
    end

    private

    def sets_on(day)
      @sets_on ||= {}
      @sets_on[day] ||= build_sets(day)
    end

    def build_sets(day)
      from = Time.find_zone(TZ).local(day.year, day.month, day.day)
      range = from...(from + 1.day)
      meta = IgInsightSnapshot.where(kind: "story", day: day).to_a.index_by(&:external_id)
      muse = MuseRecord.where(record_type: CONTENT).where("(payload->>'posted_at')::timestamptz >= ? AND (payload->>'posted_at')::timestamptz < ?", range.first, range.last).to_a
      muse_by_media = muse.index_by { |r| r.payload["ig_media_id"].to_s }
      metrics = muse_metrics(muse.map(&:external_id))

      keys = (meta.values.map(&:account_key) + muse.filter_map { |r| r.payload["account"] }).uniq
      keys.filter_map do |key|
        ids = (meta.values.select { |m| m.account_key == key }.map(&:external_id) +
               muse.select { |r| r.payload["account"] == key }.map { |r| r.payload["ig_media_id"].to_s }).uniq.reject(&:blank?)
        cards = ids.map { |id| card(id, meta[id], muse_by_media[id], metrics) }
                   .sort_by { |c| c.posted_at || Time.at(0) }
        next if cards.empty?

        cards.each_with_index { |c, i| c.index = i + 1 }
        Set.new(key: key, product: products[key] || "@#{key}", followers: followers(key, day), cards: cards,
                source_note: source_note(cards))
      end
    end

    def card(id, snap, rec, metrics)
      p = rec&.payload || {}
      mm = rec && metrics[rec.external_id]
      text = p["text"].to_s
      link_url = p["link_url"].presence
      topic = p["topic"].presence || rec&.title.presence || snap&.caption.presence
      Card.new(
        id: id,
        posted_at: snap&.posted_at || self.class.parse_time(p["posted_at"]),
        topic: clean_topic(topic),
        role: ROLE.find { |_, cats| cats.include?(p["topic_category"].to_s) }&.first,
        reach: snap&.m(:reach) || mm&.dig("reach"),
        views: snap&.m(:views) || mm&.dig("views"),
        source: snap ? "Meta" : (mm ? "Muse" : nil),
        measured_at: snap&.fetched_at || self.class.parse_time(mm&.dig("measured_at")),
        image_url: snap&.image_url.presence || Array(p["crm_image_urls"]).first.presence,
        permalink: snap&.permalink.presence || p["permalink"].presence,
        link_known: rec.present? && (p.key?("link_url") || p["topic_category"].present? || mm&.dig("link_clicks")),
        has_link: link_url.present? || text.include?("連結貼紙") || mm&.dig("link_clicks").to_i.positive?,
        link_text: text[/連結貼紙[:：]\s*(.+)/, 1]&.strip.presence || (link_url ? text.squish.truncate(60).presence : nil),
        link_clicks: mm&.dig("link_clicks")
      )
    end

    # Muse 沒標主題時只會寫「第1張」「2026-12-21限動 1/7」這類流水號，當成沒有主題
    def clean_topic(topic)
      t = topic.to_s.sub(/\A.*?限動\s*\d{4}-\d{2}-\d{2}\s*/, "").sub(/\A\d{4}-\d{2}-\d{2}限動\s*/, "").strip
      t.blank? || t.match?(/\A(第\s*\d+\s*張|\d+\s*\/\s*\d+)\z/) ? "（Muse 沒標主題）" : t
    end

    def muse_metrics(external_ids)
      return {} if external_ids.empty?

      MuseRecord.where(record_type: METRICS).where("payload->>'post_id' IN (?)", external_ids).to_a
                .group_by { |r| r.payload["post_id"] }
                .transform_values { |rs| rs.max_by { |r| r.payload["measured_at"].to_s }.payload }
    end

    def source_note(cards)
      sources = cards.filter_map(&:source).uniq
      at = cards.filter_map(&:measured_at).max
      first = cards.filter_map(&:posted_at).min
      hours = at && first ? ((at - first) / 3600.0).round : nil
      label = sources.include?("Meta") ? "Meta 官方" : (sources.include?("Muse") ? "Muse 回報" : "沒有數字")
      label += "＋Muse（連結點擊）" if sources.include?("Meta") && cards.any? { |c| c.link_known && c.has_link }
      return label unless at

      "#{label}・#{at.in_time_zone(TZ).strftime('%-m/%-d %H:%M')} 抓#{hours ? "（發布後約 #{hours} 小時的累計）" : ''}"
    end

    public

    # 同一個 Muse 帳號底下有好幾個 IG 時，用這裡的名稱分開（優先於 Muse 帳號的產品名稱）
    ACCOUNT_NAMES = { "chloechao0527" => "Chloe IG", "shengting_official" => "公司官方 IG", "shengting.probiotic" => "益生菌" }.freeze

    def products
      @products ||= ACCOUNT_NAMES.merge(raw_products.reject { |k, _| ACCOUNT_NAMES.key?(k) })
    end

    def raw_products
      MuseRecord.where(record_type: Muse::IgPerformance::CONTENT_TYPES.keys + [Muse::IgPerformance::DAILY_TYPE])
                              .where("payload->>'account' IS NOT NULL")
                              .distinct.pluck(Arel.sql("payload->>'account'"), :muse_account_id)
                              .then { |pairs| names = MuseAccount.where(id: pairs.map(&:last)).pluck(:id, :product_name).to_h; pairs.to_h { |a, id| [a, names[id]] } }
    end

    private

    def followers(key, day)
      meta = IgInsightSnapshot.where(kind: "account_day", account_key: key).where("day <= ?", day).order(day: :desc)
                              .detect { |r| r.m(:followers) }&.m(:followers)
      meta || MuseRecord.where(record_type: DAILY).where("payload->>'account' = ? AND payload->>'date' <= ?", key, day.iso8601)
                        .order(Arel.sql("payload->>'date' DESC"), received_at: :desc).limit(5).to_a
                        .detect { |r| r.payload["followers"] }&.payload&.dig("followers")
    end

    # 成交優先：有可歸因的已付款訂單→指出沿用哪張；有點擊、追蹤完整、觀察期結束 0 筆→檢查商品頁／優惠／結帳；
    # 沒建專屬連結→沿用原本的內容建議，再加「今晚改用專屬連結」，並照實寫出同期同商品銷售
    def with_orders(set, base)
      r = results.for(set)
      money = ->(v) { "NT$#{v.to_i.to_s.reverse.scan(/\d{1,3}/).join(',').reverse}" }
      if r.paid.any?
        by_card = r.paid.filter_map { |o| o.source&.card_index }.tally
        idx, n = by_card.max_by { |_, c| c }
        c = idx && set.cards[idx - 1]
        Action.new(key: set.key, product: set.product,
                   title: c ? "沿用第 #{c.index} 張的寫法（有已付款訂單）" : "沿用這組的連結和優惠（有已付款訂單）",
                   how: c ? "素材「#{c.topic.truncate(16)}」#{c.link_text ? "、貼紙「#{c.link_text.truncate(18)}」" : ''}和同一套優惠照用，其他張可以換。" : "連結和優惠照用，下次改成每張導購卡各自的連結，才知道是哪張成交。",
                   why: "可歸因已付款 #{r.paid.size} 筆 #{money.(r.paid_amount)}#{c ? "（第 #{c.index} 張 #{n} 筆）" : ''}；連結點擊 #{set.clicks || '沒有資料'}。",
                   judge: "已付款筆數、金額，跟這次的 #{r.paid.size} 筆／#{money.(r.paid_amount)} 比。", card_ids: [c&.id].compact)
      elsif r.state == :zero && set.clicks.to_i.positive?
        Action.new(key: set.key, product: set.product,
                   title: "有點擊但 0 筆可歸因訂單：先檢查商品頁、優惠、結帳",
                   how: "用這組的專屬連結自己點一次：商品頁打得開、優惠價有出現、結帳能走完；有問題先修好再發。",
                   why: "連結點擊 #{set.clicks} 次，發文後 24 小時已過、訂單和 GA4 都已同步，沒有一筆從這組連結下單。",
                   judge: "下單筆數和已付款筆數。", card_ids: set.link_cards.map(&:id))
      else
        if r.state == :untracked
          base.how = "#{base.how} 今晚連結貼紙改用專屬連結（表格下方「今晚的專屬連結」產生），才算得出這組帶來幾筆訂單。"
          base.why = "#{base.why} 發文後 24 小時同商品賣 #{r.product_sales.size} 筆（已付款 #{money.(r.sales_amount)}），來源未確認。" if r.product_sales.any?
          base.judge = "#{base.judge.delete_suffix('。')}；專屬連結帶來的下單、付款筆數。"
        end
        base
      end
    end

    # 每個帳號一個動作。依序檢查，第一個成立的就用（每條都要有這組資料當依據）
    def action_for(set)
      first = set.first
      comp = comparable(set)
      base = Action.new(key: set.key, product: set.product)
      times = sets.filter_map { |s| s.first&.posted_at }
      majority = times.map { |t| t.in_time_zone(TZ).hour }.tally.max_by { |_, c| c }&.first
      off_time = majority && first&.posted_at && (first.posted_at.in_time_zone(TZ).hour - majority).abs >= 2
      reposted = set.price_cards.size >= 2 && set.price_cards.filter_map(&:reach).then { |r| r.size >= 2 && r.min < r.max * 0.3 }

      if set.roles_known? && set.price_cards.empty?
        link = set.link_cards.last
        base.title = "今晚最後一張補價格卡＋連結貼紙"
        base.how = "貼紙直接寫實際方案和價格，跟圖卡上的數字一致。"
        base.why = "#{fmt_day(@day)} 這組 #{set.cards.size} 張沒有價格卡" +
                   (link ? "；連結貼在第 #{link.index} 張「#{link.topic.truncate(14)}」#{link.link_text ? "（貼紙：#{link.link_text.truncate(16)}）" : ''}，點擊 #{link.link_clicks || '沒有資料'}" : "，也沒有連結貼紙") + "。"
        base.judge = "價格卡的觸及、連結點擊和點擊率，先建立#{set.product}自己的基準。"
        base.card_ids = [link&.id].compact
      elsif comp && first.reach && comp.last.first.reach >= first.reach * 1.5
        d, s = comp
        base.title = "第一張換成像 #{fmt_day(d)} 那樣的開頭"
        base.how = "其他張、優惠和張數不動，只改第 1 張：參考 #{fmt_day(d)}「#{s.first.topic.truncate(18)}」#{s.first.video? ? '（影片）' : ''}。"
        base.why = "#{fmt_day(d)} #{fmt_time(s.first.posted_at)} 那組首張觸及 #{s.first.reach}，#{fmt_day(@day)} #{fmt_time(first.posted_at)}「#{first.topic.truncate(14)}」只有 #{first.reach}。" \
                   "兩次發布時段不同，這次盡量固定時段再比。"
        base.judge = "首張觸及和第 2 張觸及，跟 #{fmt_day(d)} 的 #{s.first.reach}／#{s.cards[1]&.reach || '—'} 比。"
        base.card_ids = [first.id]
      elsif off_time
        base.title = "發布時間改成跟其他帳號同一時段"
        base.how = "內容、張數先不動，只改發布時間（#{fmt_day(@day)} 其他帳號多在 #{majority} 點多發），才看得出差距是內容還是時段。"
        base.why = "#{fmt_day(@day)} 這組 #{fmt_time(first.posted_at)} 發，其他帳號大多 #{majority} 點多；首張觸及佔粉絲 #{set.reach_pct ? "#{set.reach_pct}%" : '—'}。"
        base.judge = "首張觸及 ÷ 粉絲，跟這次的 #{set.reach_pct ? "#{set.reach_pct}%" : '—'} 比。"
        base.card_ids = [first.id]
      elsif reposted
        old, final = set.price_cards.minmax_by { |c| c.reach.to_i }
        base.title = "照這組結構再發，價格卡一次定稿"
        base.how = "第 #{final.index} 張價格卡的貼紙文字和圖先確認好再發，不要刪掉重發。"
        base.why = "#{fmt_day(@day)} 第 #{old.index} 張舊價格卡刪掉重發，只有 #{old.reach} 人看到；定稿那張觸及 #{final.reach}、點擊 #{final.link_clicks || '沒有資料'}。"
        base.judge = "價格卡點擊率，跟這次的 #{final.ctr ? "#{final.ctr.round(1)}%" : '—'} 比。"
        base.card_ids = [old.id, final.id]
      elsif (c = set.link_cards.find { |x| x.link_state == :no_data })
        base.title = "第 #{c.index} 張有連結，但沒有點擊數字：請回報連結點擊"
        base.how = "今晚發完照常發；明早請在 Muse 回報這張的 link clicks（IG 洞察→連結點擊），沒有就寫 0。"
        base.why = "第 #{c.index} 張「#{c.topic.truncate(14)}」有放連結，觸及 #{c.reach || '—'}，點擊欄位是空的，分不出是 0 還是沒抓到。"
        base.judge = "先確認這張的連結點擊有數字，再算點擊率。"
        base.card_ids = [c.id]
      elsif (c = set.link_cards.find { |x| x.link_state == :zero })
        base.title = "第 #{c.index} 張連結 0 點擊：貼紙改寫實際方案和價格"
        base.how = "貼紙寫具體方案（例：幾瓶多少、平均一瓶多少），跟圖卡一致。"
        base.why = "第 #{c.index} 張觸及 #{c.reach || '—'}、連結點擊 0#{c.link_text ? "，貼紙原文：#{c.link_text.truncate(18)}" : ''}。"
        base.judge = "這張的連結點擊和點擊率。"
        base.card_ids = [c.id]
      else
        base.title = set.link_cards.any? ? "維持這組結構" : "請 Muse 補上每張的主題和有沒有連結"
        base.how = set.link_cards.any? ? "張數、時段、優惠不變，再發一晚確認不是單次波動。" : "目前只拿到數字，不知道哪張是價格卡、有沒有放連結，沒辦法給內容建議。"
        base.why = "首張觸及 #{first&.reach || '—'}（佔粉絲 #{set.reach_pct ? "#{set.reach_pct}%" : '—'}），最後一張剩 #{set.keep_pct ? "#{set.keep_pct}%" : '—'}。"
        base.judge = "首張觸及 ÷ 粉絲和價格卡點擊。"
        base.card_ids = [first&.id].compact
      end
      base
    end

    def fmt_day(d) = "#{d.month}/#{d.day}（#{%w[日 一 二 三 四 五 六][d.wday]}）"
    def fmt_time(t) = t ? t.in_time_zone(TZ).strftime("%H:%M") : "—"
  end
end

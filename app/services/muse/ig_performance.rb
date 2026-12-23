# frozen_string_literal: true

# Muse IG 成效：把 Muse 送來的 IG 工作數據（規格見 artifact「Muse → CRM：IG 工作數據回傳規格」）整理成績效頁要的資料。
#
# 讀的 record_type：
#   IG貼文 / IG限動       → 產量（依 posted_at 的台灣日期）
#   IG貼文數據            → 每則的成效，post_id 對到貼文/限動的 id；7d 優先、其次 24h、再其次最新 measured_at
#   IG私訊               → 誰因為哪一則來私訊；IG 對 CRM 會員（含分身），列私訊日（含當天）之後的已付款訂單，每天匯入訂單後自動更新
#   IG帳號每日數據         → 追蹤數等（date 是 IG 實際的日期，會落後 1–2 天）
# 一把金鑰可以送多個 IG（例：公司 Chloe IG 送 @chloechao0527＋@shengting_official）：每筆用最外層 "account" 標是哪個 IG，
# 私訊的 "account" 是客人傳給哪個 IG（客人帳號在 ig_account）。沒填 account 的舊資料算這把金鑰最早出現的那個 IG。
# 傳 ig: 只看那個 IG；IG貼文數據 靠 post_id 對到貼文，不另外篩。
# 數字欄位 Muse 填 null＝IG 沒給（例如限動觀看太少被 IG 隱藏），畫面顯示「IG 未提供」，不當 0。
module Muse
  class IgPerformance
    TZ = "Asia/Taipei"
    CONTENT_TYPES = { "IG貼文" => "貼文", "IG限動" => "限動" }.freeze
    METRICS_TYPE = "IG貼文數據"
    DM_TYPE = "IG私訊"
    DAILY_TYPE = "IG帳號每日數據"
    METRIC_KEYS = %w[reach views likes comments saves shares profile_visits follows link_clicks story_replies story_exits].freeze
    CHECKPOINT_RANK = { "7d" => 2, "24h" => 1 }.freeze
    PAID = "已付款"

    attr_reader :from, :to

    def initialize(account, from:, to:, ig: nil)
      @account = account
      @from = from
      @to = to
      @ig = self.class.norm(ig)
      records = MuseRecord.where(muse_account_id: account.id,
                                 record_type: CONTENT_TYPES.keys + [METRICS_TYPE, DM_TYPE, DAILY_TYPE]).to_a
      @primary_ig = self.class.ig_handles(account).first
      records = records.select { |r| r.record_type == METRICS_TYPE || ig_of(r) == @ig } if @ig
      @records = records
    end

    def self.ig_types
      CONTENT_TYPES.keys + [METRICS_TYPE, DM_TYPE, DAILY_TYPE]
    end

    def self.norm(v) = v.to_s.delete_prefix("@").strip.downcase.presence

    # 這把金鑰送過哪些 IG（依第一次出現的順序）；只有一個或都沒填 account 就是 0–1 個
    def self.ig_handles(account)
      MuseRecord.where(muse_account_id: account.id, record_type: ig_types - [METRICS_TYPE])
                .where("payload->>'account' IS NOT NULL AND payload->>'account' <> ''")
                .group("lower(trim(both '@' from payload->>'account'))").order(Arel.sql("MIN(received_at)"))
                .pluck(Arel.sql("lower(trim(both '@' from payload->>'account'))"))
    end

    # 期間內每一則貼文／限動（新到舊）
    def contents
      @contents ||= begin
        all = @records.select { |r| CONTENT_TYPES.key?(r.record_type) }.map { |r| build_content(r) }
        all.select { |c| c[:date] && c[:date].between?(from, to) }
           .sort_by { |c| [c[:posted_at] || Time.at(0), c[:series_no] || 0] }.reverse
      end
    end

    # 期間內的新私訊（新到舊），附 CRM 會員與私訊後訂單
    def dms
      @dms ||= api_dms || muse_dms
    end

    # 私訊來源：CRM 有直接接 IG 官方私訊（/ig_inbox，META_IG_ACCOUNTS）的帳號用官方資料，
    # 不靠 Muse 送（有些 Muse 依 Instagram 規則不逐筆送私訊）；沒接的帳號照舊用 Muse 送的 IG私訊。
    # 暫時修正：IG 沒連 FB 粉專（META_IG_ACCOUNTS 沒填 page_id、用系統用戶權杖）時，Meta App 在開發模式
    # 只回得到 App 成員的私訊（例：全能只看到 Chloe 1 筆），官方資料不完整 → 仍用 Muse 送的。連上粉專填 page_id 後自動改用官方。
    def dm_source = api_dm_key ? :ig_api : :muse

    def api_dm_key
      return @api_dm_key if defined?(@api_dm_key)

      key = @ig || @primary_ig
      @api_dm_key = key && page_linked?(key) && real_customer_dms?(key) ? key : nil
    end

    # 只有自家帳號（例如 Chloe 測試）的對話不算：Meta 沒給客人私訊時（App 權限不足）日報繼續用 Muse 送的
    def real_customer_dms?(key)
      own = IgInbox::Client.accounts.map(&:key)
      IgConversation.where(account_key: key).where.not(customer_username: own).exists?
    end

    def page_linked?(key)
      IgInbox::Client.accounts.any? { |a| a.key == key.to_s.delete_prefix("@").downcase && a.page_id.present? }
    end

    # 期間內（台北時間）有訊息往來的每一位客人一筆：誰先傳看整段對話的第一則、回覆狀態看現在最後一句是誰講的
    def api_dms
      key = api_dm_key
      return nil unless key

      range = from.in_time_zone(TZ).beginning_of_day..to.in_time_zone(TZ).end_of_day
      msgs = IgMessage.joins(:ig_conversation).where(ig_conversations: { account_key: key }, sent_at: range)
                      .order(:sent_at).to_a
      convs = IgConversation.where(id: msgs.map(&:ig_conversation_id).uniq).index_by(&:id)
      firsts = IgMessage.where(ig_conversation_id: convs.keys).group(:ig_conversation_id).minimum(:sent_at)
      first_from = IgMessage.where(ig_conversation_id: convs.keys).order(:ig_conversation_id, :sent_at)
                            .select("DISTINCT ON (ig_conversation_id) ig_conversation_id, from_customer").to_h { |m| [m.ig_conversation_id, m.from_customer] }
      list = msgs.group_by(&:ig_conversation_id).filter_map do |cid, ms|
        c = convs[cid]
        next unless c

        at = ms.first.sent_at.in_time_zone(TZ)
        last_customer = ms.reverse.find(&:from_customer)
        payload = {
          "started_by" => first_from[cid] == false ? "account" : "customer",
          "last_message_from" => c.awaiting_reply ? "customer" : "account",
          "status" => c.awaiting_reply ? "未回覆" : "已回覆",
          "ig_account" => c.customer_username,
        }
        record = ApiDmRecord.new(payload, "ig_api_#{c.conversation_id}", c.last_message_at || at, firsts[cid])
        {
          record: record, handle: Muse::MemberLookup.normalize(c.customer_username), raw_handle: c.customer_username || c.display_name,
          at: at, date: at.to_date, source_type: nil, source_basis: nil, source: nil, source_permalink: nil,
          intent: c.category.presence, products_asked: [],
          summary: (last_customer || ms.last).text.to_s.truncate(120), status: payload["status"],
          member: nil, orders: [], revenue: 0
        }
      end
      attach_orders(list)
      list.sort_by { |d| d[:at] || Time.at(0) }.reverse
    end

    ApiDmRecord = Struct.new(:payload, :external_id, :received_at, :first_message_at)

    def muse_dms
      begin
        # 同一位客人只留最後收到的一筆（12/21 起 Muse 私訊 id 改成「帳號_dm_客人」，舊 id 的紀錄不再更新）
        list = @records.select { |r| r.record_type == DM_TYPE }.map { |r| build_dm(r) }
                       .group_by { |d| [ig_of(d[:record]), d[:handle] || d[:record].external_id] }
                       .map { |_, ds| ds.max_by { |d| d[:record].received_at } }
                       .select { |d| d[:date] && d[:date].between?(from, to) }
        attach_orders(list)
        list.sort_by { |d| d[:at] || Time.at(0) }.reverse
      end
    end

    # IG 帳號每日數據（依 IG 日期新到舊；同一天多筆取最後收到的）
    def account_days
      @account_days ||= @records.select { |r| r.record_type == DAILY_TYPE }
                                .filter_map { |r| (d = to_date(p(r)["date"])) && { date: d, data: p(r), received_at: r.received_at } }
                                .group_by { |x| x[:date] }.map { |_, xs| xs.max_by { |x| x[:received_at] } }
                                .sort_by { |x| x[:date] }.reverse
    end

    # 每日表：期間內每一天（新到舊）
    def daily_rows
      by_date = contents.group_by { |c| c[:date] }
      dm_by_date = dms.group_by { |d| d[:date] }
      acc = account_days.index_by { |x| x[:date] }
      (from..to).to_a.reverse.map do |date|
        cs = by_date[date] || []
        {
          date: date,
          posts: cs.count { |c| c[:kind] == "貼文" && c[:format] != "Reels" },
          reels: cs.count { |c| c[:format] == "Reels" },
          stories: cs.count { |c| c[:kind] == "限動" },
          dms: (dm_by_date[date] || []).size,
          account: acc[date]&.dig(:data)
        }
      end
    end

    def summary
      buyers = dms.select { |d| d[:orders].any? }
      latest = account_days.first
      in_range = account_days.select { |x| x[:date].between?(from, to) }
      {
        posts: contents.count { |c| c[:kind] == "貼文" },
        stories: contents.count { |c| c[:kind] == "限動" },
        dms: dms.size,
        dm_members: dms.count { |d| d[:member] },
        buyers: buyers.size,
        revenue: buyers.sum { |d| d[:revenue] },
        followers: latest&.dig(:data, "followers"),
        followers_on: latest&.dig(:date),
        new_follows: sum_or_nil(in_range.map { |x| x[:data]["new_follows"] }),
        unfollows: sum_or_nil(in_range.map { |x| x[:data]["unfollows"] }),
        reach: sum_or_nil(contents.map { |c| c.dig(:metrics, "reach") }),
        metrics_missing: contents.count { |c| c[:metrics_status] == :overdue }
      }
    end

    private

    # 這筆屬於哪個 IG：最外層 account，沒填＝這把金鑰第一個 IG
    def ig_of(r) = self.class.norm(p(r)["account"]) || @primary_ig

    def p(r)
      r.payload.is_a?(Hash) ? r.payload : {}
    end

    def build_content(r)
      d = p(r)
      at = to_time(d["posted_at"])
      kind = CONTENT_TYPES[r.record_type]
      metric = metrics_by_post[r.external_id.to_s] || metrics_by_post[d["id"].to_s]
      {
        record: r, kind: kind, format: d["format"].presence || kind,
        posted_at: at, date: at&.to_date,
        title: r.title.presence || d["topic"], topic: d["topic"], category: d["topic_category"],
        series: d["series"], series_no: d["series"].to_s[/\A\d+/]&.to_i,
        product: d["product"], permalink: d["permalink"].presence, link_url: d["link_url"].presence,
        has_offer: d["has_offer"], cta: d["cta"].presence,
        text: d["text"].presence || d["caption"].presence,
        images: Array(d["crm_image_urls"]).presence || (Array(d["image_urls"]) + Array(d["image_url"])).select { |u| u.is_a?(String) && u.start_with?("http") },
        image_error: d["crm_image_error"].presence,
        metrics: metric&.dig(:data), checkpoint: metric&.dig(:checkpoint), measured_at: metric&.dig(:measured_at),
        metrics_status: metrics_status(kind, at, metric),
        dm_count: dm_counts[r.external_id.to_s].to_i
      }
    end

    # :ok 有數字／:hidden 有回填但 IG 沒給數字／:waiting 還沒到回填時間／:overdue 該回填沒回填
    def metrics_status(kind, at, metric)
      if metric
        METRIC_KEYS.any? { |k| metric[:data][k].is_a?(Numeric) } ? :ok : :hidden
      elsif at.nil? || at > (kind == "限動" ? 24.hours.ago : 2.days.ago)
        :waiting
      else
        :overdue
      end
    end

    def metrics_by_post
      @metrics_by_post ||= @records.select { |r| r.record_type == METRICS_TYPE }.filter_map do |r|
        d = p(r)
        next if d["post_id"].blank?

        { post_id: d["post_id"].to_s, checkpoint: d["checkpoint"].to_s, measured_at: to_time(d["measured_at"]) || r.received_at, data: d }
      end.group_by { |m| m[:post_id] }.transform_values do |ms|
        ms.max_by { |m| [CHECKPOINT_RANK.fetch(m[:checkpoint], 0), m[:measured_at]] }
      end
    end

    def dm_counts
      @dm_counts ||= @records.select { |r| r.record_type == DM_TYPE }
                             .map { |r| p(r)["source_post_id"].to_s }.reject(&:blank?).tally
    end

    def content_index
      @content_index ||= @records.select { |r| CONTENT_TYPES.key?(r.record_type) }.index_by { |r| r.external_id.to_s }
    end

    def build_dm(r)
      d = p(r)
      at = to_time(d["first_message_at"]) || r.received_at.in_time_zone(TZ)
      handle = Muse::MemberLookup.normalize(d["ig_account"])
      src = content_index[d["source_post_id"].to_s]
      {
        record: r, handle: handle, raw_handle: d["ig_account"], at: at, date: at.to_date,
        source_type: d["source_type"].presence, source_basis: d["source_basis"].presence,
        source: src && (src.title.presence || p(src)["topic"]), source_permalink: src && p(src)["permalink"],
        intent: d["intent"].presence, products_asked: Array(d["products_asked"]).compact_blank,
        summary: d["summary"].presence || r.content, status: d["status"].presence,
        member: nil, orders: [], revenue: 0
      }
    end

    # 私訊的 IG → CRM 會員（同 IG 分身合併），列私訊日（含當天）之後的已付款訂單
    def attach_orders(list)
      handles = list.filter_map { |d| d[:handle] }.uniq
      return if handles.empty?

      sql = Muse::IgMemberMatcher::NORMALIZED_IG_SQL
      customers = ShoplineCustomer.where("#{sql} IN (:h)", h: handles).select("shopline_customers.*, #{sql} AS normalized_ig").to_a
      return if customers.empty?

      by_handle = customers.group_by(&:normalized_ig)
      start = list.map { |d| d[:date] }.min
      rows = ShoplineOrder.where(shopline_customer_id: customers.map(&:id), payment_status: PAID)
                          .where.not(order_number: [nil, ""])
                          .where("order_date >= ?", start.beginning_of_day)
                          .group(:shopline_customer_id, :order_number)
                          .pluck(:shopline_customer_id, :order_number, Arel.sql("MIN(order_date)"), Arel.sql("MAX(total_amount)"),
                                 Arel.sql("string_agg(DISTINCT product_name, '、')"))
      orders_by_customer = rows.group_by(&:first)
      now_date = Time.current.in_time_zone(TZ).to_date

      list.each do |d|
        d[:days_since] = (now_date - d[:date]).to_i
        cs = by_handle[d[:handle]]
        next unless cs

        main = cs.max_by { |c| c.membership_level.present? ? 1 : 0 }
        d[:member] = { name: main.full_name, level: main.membership_level.presence || "一般會員", count: cs.size, customer_ids: cs.map(&:id) }
        orders = cs.flat_map { |c| orders_by_customer[c.id] || [] }.filter_map do |_, number, date, amount, names|
          od = date&.in_time_zone(TZ)&.to_date
          next unless od && od >= d[:date]

          { number: number, date: od, amount: amount.to_i, products: names, day_n: (od - d[:date]).to_i }
        end.sort_by { |o| o[:date] }
        d[:orders] = orders
        d[:revenue] = orders.sum { |o| o[:amount] }
      end
    end

    def sum_or_nil(values)
      nums = values.select { |v| v.is_a?(Numeric) }
      nums.empty? ? nil : nums.sum
    end

    def to_time(v)
      v.present? ? Time.zone.parse(v.to_s)&.in_time_zone(TZ) : nil
    rescue ArgumentError
      nil
    end

    def to_date(v)
      v.present? ? Date.parse(v.to_s) : nil
    rescue ArgumentError
      nil
    end
  end
end

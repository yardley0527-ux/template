# frozen_string_literal: true

module Muse
  # Muse IG 日報（要推到 LINE 的文字）：用 Muse 08:30 送進 CRM 的數據整理前一天的成效，
  # 再接上 Chloe 報告想看的欄位（IG帳號每日數據裡的 followers_net_change、new_followers、
  # story_link_clicks、comments_digest、topic_suggestions）。
  # 數字 null＝IG 沒給，顯示「–」；欄位整個沒傳＝Muse 還沒送，顯示「還沒收到」。
  class DailyReport
    WD = %w[日 一 二 三 四 五 六].freeze
    MISSING = "還沒收到"
    TZ = "Asia/Taipei"

    def initialize(account, day, ig: nil)
      @account = account
      @day = day
      @ig = ig
      @perf = IgPerformance.new(account, from: day, to: day, ig: ig)
    end

    def text = sections.join("\n\n")

    def sections
      [header, account_block, output_block, top_block, dm_block, new_followers_block,
       comments_block, topics_block, missing_block, links_block].compact
    end

    private

    def daily
      @daily ||= @perf.account_days.find { |x| x[:date] == @day }&.dig(:data) || {}
    end

    def contents = @contents ||= @perf.contents
    def posts = contents.select { |c| c[:kind] == "貼文" }
    def stories = contents.select { |c| c[:kind] == "限動" }

    def n(v) = v.nil? ? "–" : v.is_a?(Numeric) ? v.to_i.to_s.reverse.scan(/\d{1,3}/).join(",").reverse.then { |s| v.negative? ? "-#{s}" : s } : v.to_s

    def signed(v) = v.nil? ? "–" : (v.to_i.positive? ? "+#{v.to_i}" : v.to_i.to_s)

    def sum(list, key)
      vals = list.map { |c| c[:metrics]&.dig(key) }.compact
      vals.empty? ? nil : vals.sum
    end

    def ig_url(handle) = "https://www.instagram.com/#{handle.to_s.delete_prefix('@').strip}/"

    def field(key) = daily.key?(key) ? daily[key] : :missing

    def header
      name = [@account.product_name, @account.muse_name, (@ig && "@#{@ig}")].compact_blank.join("・")
      "📊 #{name} IG 日報｜#{@day.month}/#{@day.day}（#{WD[@day.wday]}）"
    end

    def account_block
      return "【帳號】#{MISSING} Muse 這天的帳號數據還沒送" if daily.empty?

      net = field("followers_net_change")
      net_text = net == :missing ? "淨增減 #{MISSING}" : "淨增減 #{signed(net)}"
      ["【帳號】",
       "追蹤 #{n(daily['followers'])}（#{net_text}）",
       "觸及 #{n(daily['account_reach'] || daily['reach'])}・觀看 #{n(daily['views'])}・主頁瀏覽 #{n(daily['profile_visits'])}"].join("\n")
    end

    def output_block
      clicks = field("story_link_clicks")
      clicks = sum(stories, "link_clicks") if clicks == :missing
      ["【產出】貼文 #{posts.size} 則・限動 #{stories.size} 則",
       "限動回覆 #{n(sum(stories, 'story_replies'))}・限動連結點擊 #{n(clicks)}",
       "貼文留言 #{n(sum(posts, 'comments'))}・收藏 #{n(sum(posts, 'saves'))}"].join("\n")
    end

    def top_block
      top = contents.select { |c| c[:metrics]&.dig("reach") }.max_by { |c| c[:metrics]["reach"] }
      return nil unless top

      ["【觸及最高】#{top[:kind]}「#{top[:title].to_s.truncate(24)}」觸及 #{n(top[:metrics]['reach'])}", top[:permalink]].compact.join("\n")
    end

    # 每位私訊客人一個區塊：帳號（誰先傳・類型・回覆狀態）／卡別・單數・累積／最近購買／IG 連結
    # 私訊分層，避免私訊多的帳號（例如留言關鍵字自動私訊上百人）洗版：
    #   1. ⚠️未回覆、私訊後已下單：完整區塊（卡別、購買紀錄、IG 連結），未回覆排最上面
    #   2. 客人主動・已回覆：一行（意圖・卡別・累積）＋IG 連結
    #   3. 帳號先傳・已回覆的會員：一行＋IG 連結，看哪些會員值得追
    # 帳號先傳的「售後」（給買家的售後歡迎訊息，本來就是買家）整個不列，也不算進人數、成交率。
    #   4. 帳號先傳・已回覆的非會員：只寫人數（依意圖分），名單到私訊管理頁看
    def dm_block
      return no_dm_block if @perf.dms.empty?

      dms = @perf.dms.reject { |d| aftersales_welcome?(d) }
      buyers = dms.select { |d| d[:orders].any? }
      replied = dms.to_h { |d| [d.object_id, replied?(d)] }
      full, rest = dms.partition { |d| !replied[d.object_id] || d[:orders].any? }
      customer, account = rest.partition { |d| starter(d) != "account" }
      members, others = account.partition { |d| d[:member] }
      full = full.sort_by.with_index { |d, i| [replied[d.object_id] ? 1 : 0, starter(d) == "customer" ? 0 : 1, i] }

      blocks = full.map do |d|
        handle = handle_of(d)
        tags = [starter_label(payload(d)), d[:intent].presence, replied[d.object_id] ? "已回覆" : "⚠️未回覆"]
        tags << "私訊後已下單 $#{n(d[:revenue].to_i)}" if d[:orders].any?
        ["・@#{handle}（#{tags.compact.join('・')}）", *member_lines(d[:member]), ig_url(handle)].join("\n")
      end
      blocks << compact_list("客人主動・已回覆 #{customer.size} 人", customer) if customer.any?
      blocks << compact_list("帳號先傳・已回覆的會員 #{members.size} 人", members) if members.any?
      if others.any?
        by_intent = others.map { |d| d[:intent].presence || "其他" }.tally.sort_by { |_, c| -c }.map { |k, c| "#{k} #{c}" }.join("・")
        blocks << "帳號先傳・已回覆的非會員 #{others.size} 人（#{by_intent}），名單看私訊管理"
      end

      unreplied = dms.count { |d| !replied[d.object_id] }
      by_customer = dms.count { |d| starter(d) == "customer" }
      by_account = dms.count { |d| starter(d) == "account" }
      head = "【私訊】#{dms.size} 人（客人主動 #{by_customer}・帳號先傳 #{by_account}・對到會員 #{dms.count { |d| d[:member] }}）"
      head += "\n⚠️ 未回覆 #{unreplied} 人" if unreplied.positive?
      rate = dms.any? ? "（成交率 #{(buyers.size * 100.0 / dms.size).round(1)}%）" : ""
      [head, *blocks, "私訊後已下單 #{buyers.size} 人#{rate}・$#{n(buyers.sum { |d| d[:revenue].to_i })}"].join("\n\n")
    end

    # 這天一筆私訊都沒收到：分清楚「沒人私訊」和「Muse 沒送私訊明細」（有些 Muse 依 Instagram 規則不逐筆送），
    # 不寫「0 人・成交率」免得看起來像沒人私訊。Muse 寫在 ① content 裡的私訊彙總照抄。
    def no_dm_block
      return nil if daily.empty?

      note = daily["content"].to_s
      return "【私訊】昨日無私訊" if note.match?(/(昨日|昨天|當天|今日)?(無|沒有)(新)?私訊/)

      summary = note.split(/[。；;\n]/).map(&:strip).select { |x| x.include?("私訊") }.join("；")
      ["【私訊】這個帳號沒送私訊明細，私訊成交率算不出來", (summary.present? ? "Muse 彙總：#{summary.truncate(200)}" : nil)].compact.join("\n")
    end

    def aftersales_welcome?(d) = d[:intent].to_s == "售後" && starter(d) == "account"

    # 一人一行：・@帳號（意圖・卡別・累積 $X）＋IG 連結
    def compact_list(title, dms)
      lines = dms.map do |d|
        handle = handle_of(d)
        who = d[:member] ? "#{d[:member][:level]}・累積 $#{n(member_orders(d[:member]).sum { |o| o[:amount] })}" : "非會員"
        "・@#{handle}（#{d[:intent].presence || '其他'}・#{who}）\n#{ig_url(handle)}"
      end
      [title, *lines].join("\n")
    end

    def payload(d) = d[:record].payload.is_a?(Hash) ? d[:record].payload : {}

    def handle_of(d) = (d[:handle] || d[:raw_handle]).to_s.delete_prefix("@")

    # 回覆狀態：先看 Muse 標的 status（已回覆／待回覆），沒標才看最後一句是誰講的
    def replied?(d)
      status = d[:status].to_s
      return false if status.match?(/待回覆|未回覆/)
      return true if status.include?("已回覆")

      !payload(d)["last_message_from"].to_s.match?(/customer|客人/)
    end

    # 誰先傳：Muse 的 started_by（customer／account），沒填＝不知道
    def starter(d) = (d[:record].payload.is_a?(Hash) ? d[:record].payload["started_by"] : nil).to_s

    def starter_label(payload)
      case payload["started_by"].to_s
      when "customer" then "客人主動"
      when "account" then "帳號先傳"
      end
    end

    RECENT_ORDERS = 3

    # 卡別・已付款幾單・累積消費＋最近 3 筆購買（已付款訂單，每單取 MAX(total_amount)，分身帳號合併）
    def member_lines(member)
      return ["  非會員（CRM 查不到這個 IG）"] unless member

      orders = member_orders(member)
      lines = ["  卡別：#{member[:level]}｜#{orders.size} 單・累積 $#{n(orders.sum { |o| o[:amount] })}"]
      orders.first(RECENT_ORDERS).each do |o|
        date = o[:date].year == @day.year ? "#{o[:date].month}/#{o[:date].day}" : o[:date].strftime("%Y/%-m/%-d")
        lines << "  #{date} #{o[:products]} $#{n(o[:amount])}"
      end
      lines << "  …還有 #{orders.size - RECENT_ORDERS} 單" if orders.size > RECENT_ORDERS
      lines
    end

    def member_orders(member)
      member[:customer_ids].to_a.flat_map { |id| order_rows[id] || [] }.uniq { |o| o[:number] }.sort_by { |o| o[:date] }.reverse
    end

    def order_rows
      @order_rows ||= begin
        ids = @perf.dms.flat_map { |d| d[:member]&.dig(:customer_ids).to_a }.uniq
        rows = ids.empty? ? [] : ShoplineOrder.where(shopline_customer_id: ids, payment_status: IgPerformance::PAID)
                                              .where.not(order_number: [nil, ""])
                                              .group(:shopline_customer_id, :order_number)
                                              .pluck(:shopline_customer_id, :order_number, Arel.sql("MIN(order_date)"), Arel.sql("MAX(total_amount)"),
                                                     Arel.sql("string_agg(product_name || CASE WHEN quantity > 1 THEN '×' || quantity ELSE '' END, '、' ORDER BY id)"))
        rows.group_by(&:first).transform_values do |rs|
          rs.map do |_, num, date, amt, products|
            { number: num, date: date.in_time_zone(TZ).to_date, amount: amt.to_f, products: products.to_s.truncate(40) }
          end
        end
      end
    end

    def new_followers_block
      v = field("new_followers")
      body = case v
             when :missing then MISSING
             when nil then "IG 沒給完整清單"
             when Array then v.empty? ? "沒有新追蹤" : "\n" + v.map { |h| "・@#{h.to_s.delete_prefix('@')}\n#{ig_url(h)}" }.join("\n")
             else v.to_s
             end
      "【新粉絲】#{body}"
    end

    def comments_block
      v = field("comments_digest")
      "【留言重點】\n#{v == :missing ? MISSING : (v.presence || '無新留言')}"
    end

    def topics_block
      v = field("topic_suggestions")
      body = v == :missing ? MISSING : v.is_a?(Array) ? v.each_with_index.map { |t, i| "#{i + 1}. #{t}" }.join("\n") : (v.presence || "–")
      "【今日主題建議】\n#{body}"
    end

    def links_block
      base = "https://st-crm-v2.onrender.com/muse_records"
      ["👉 完整成效", "#{base}/performance?account_id=#{@account.id}", "👉 私訊管理", "#{base}/ig?account_id=#{@account.id}"].join("\n")
    end

    def missing_block
      miss = contents.count { |c| c[:metrics_status] == :overdue }
      miss.positive? ? "【待補】該回填沒回填 #{miss} 則" : nil
    end
  end
end

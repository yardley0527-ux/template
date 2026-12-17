# frozen_string_literal: true

module Muse
  # Muse IG 日報（要推到 LINE 的文字）：用 Muse 08:30 送進 CRM 的數據整理前一天的成效，
  # 再接上 Chloe 報告想看的欄位（IG帳號每日數據裡的 followers_net_change、new_followers、
  # story_link_clicks、comments_digest、topic_suggestions）。
  # 數字 null＝IG 沒給，顯示「–」；欄位整個沒傳＝Muse 還沒送，顯示「還沒收到」。
  class DailyReport
    WD = %w[日 一 二 三 四 五 六].freeze
    MISSING = "還沒收到"

    def initialize(account, day)
      @account = account
      @day = day
      @perf = IgPerformance.new(account, from: day, to: day)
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
      name = [@account.product_name, @account.muse_name].compact_blank.join("・")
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

    # 每位私訊客人一行：@帳號｜類型｜會員／非會員｜已下單金額或客人最後發話
    def dm_block
      # 客人主動私訊排前面
      dms = @perf.dms.sort_by.with_index { |d, i| [starter(d) == "customer" ? 0 : 1, i] }
      buyers = dms.select { |d| d[:orders].any? }
      lines = dms.map do |d|
        p = d[:record].payload.is_a?(Hash) ? d[:record].payload : {}
        # 回覆狀態：先看 Muse 標的 status（已回覆／待回覆），沒標才看最後一句是誰講的
        status = d[:status].to_s
        replied = if status.match?(/待回覆|未回覆/) then false
                  elsif status.include?("已回覆") then true
                  else !p["last_message_from"].to_s.match?(/customer|客人/)
                  end
        handle = d[:handle] || d[:raw_handle]
        parts = ["@#{handle.to_s.delete_prefix('@')}", starter_label(p), d[:intent].presence, member_info(d[:member])]
        parts << (replied ? "已回覆" : "⚠️未回覆")
        parts << "已下單 $#{n(d[:revenue].to_i)}" if d[:orders].any?
        "・#{parts.compact.join('｜')}\n#{ig_url(handle)}"
      end
      by_customer = dms.count { |d| starter(d) == "customer" }
      by_account = dms.count { |d| starter(d) == "account" }
      ["【私訊】#{dms.size} 人（客人主動 #{by_customer}・帳號先傳 #{by_account}・對到會員 #{dms.count { |d| d[:member] }}）",
       *lines,
       "私訊後已下單 #{buyers.size} 人・$#{n(buyers.sum { |d| d[:revenue].to_i })}"].join("\n")
    end

    # 誰先傳：Muse 的 started_by（customer／account），沒填＝不知道
    def starter(d) = (d[:record].payload.is_a?(Hash) ? d[:record].payload["started_by"] : nil).to_s

    def starter_label(payload)
      case payload["started_by"].to_s
      when "customer" then "客人主動"
      when "account" then "帳號先傳"
      end
    end

    # 卡別・已付款幾單・累積消費（已付款訂單，每單取 MAX(total_amount)，分身帳號合併）
    def member_info(member)
      return "非會員" unless member

      ids = member[:customer_ids].to_a
      orders = ids.flat_map { |id| order_totals[id] || [] }.uniq(&:first)
      "#{member[:level]}・#{orders.size} 單・累積 $#{n(orders.sum(&:last))}"
    end

    def order_totals
      @order_totals ||= begin
        ids = @perf.dms.flat_map { |d| d[:member]&.dig(:customer_ids).to_a }.uniq
        ids.empty? ? {} : ShoplineOrder.where(shopline_customer_id: ids, payment_status: IgPerformance::PAID)
                                       .where.not(order_number: [nil, ""])
                                       .group(:shopline_customer_id, :order_number)
                                       .pluck(:shopline_customer_id, :order_number, Arel.sql("MAX(total_amount)"))
                                       .group_by(&:first).transform_values { |rs| rs.map { |_, num, amt| [num, amt.to_f] } }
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

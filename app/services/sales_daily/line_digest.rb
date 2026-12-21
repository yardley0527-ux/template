# frozen_string_literal: true

module SalesDaily
  # 匯入前一天訂單後，推到有訂閱「sales_daily」的 LINE 群組（苼莛國際-銷售後台）：
  # 1. 前一天 SL 訂單數量（新舊客）
  # 2. 當月 1 號到前一天的累計業績（日目標 DAILY_TARGET 達標天數）
  # 3. 前一天的卡別、年齡層
  # 4. 前一天熱銷商品 Top 5（依數量）
  # 星期一一次匯入五六日時合併成一份（同 /daily_dashboard 星期一看三天）：數量段多列每天一行，
  # 卡別、年齡層、熱銷是這幾天合計。要報哪幾天看上次發到哪天（LineDigestDelivery.pending_days）。
  # 新舊客、整單金額的口徑跟訂單簡報（OrderBrief::Report）一樣：當天以前全部歷史＋IG 分身。
  # 所以數字會跟 /daily_dashboard 有小差異（後台用「查詢區間開始前有沒有買過」）。
  class LineDigest
    TOPIC = "sales_daily"
    DAILY_TARGET = 150_000 # 同 DailyDashboardController::DAILY_TARGET
    LEVELS = %w[黑卡 金卡 銀卡 白卡 一般會員].freeze
    AGE_BANDS = ["20以下", "20-29", "30-39", "40-49", "50-59", "60+", "未知"].freeze
    TOP_PRODUCTS = 5
    WEEKDAYS = %w[日 一 二 三 四 五 六].freeze

    def self.after_import
      call(LineDigestDelivery.pending_days(TOPIC, through: Date.current - 1))
    rescue StandardError => e
      Rails.logger.warn("[sales_daily] LINE 推播失敗：#{e.class}: #{e.message}")
      0
    end

    # days：一天（Date）或連續幾天（Range）
    def self.call(days, force: false)
      new(days).call(force: force)
    end

    def initialize(days, line: LineBot::Client.new)
      days = days.is_a?(Range) ? days : days..days
      @days = days.first.to_date..days.last.to_date
      @day = @days.last
      @line = line
    end

    # 回傳發送的群組數；沒設定 LINE、沒有訂閱群組、最後一天沒訂單（還沒匯入）、已發過都回 0。
    # 已發紀錄記在最後一天
    def call(force: false)
      return 0 unless LineBot::Client.configured?

      groups = LineBotGroup.subscribed_to(TOPIC).to_a
      return 0 if groups.empty? || !pushable?

      LineDigestDelivery.deliver_once(TOPIC, @day, force: force) { push(groups) }
    end

    def pushable? = !totals[@day].empty?

    # 直接發給這些群組，不看也不記「已發送」（/line_bot_groups 補發單一群組用）；回傳群組數
    def push(groups)
      texts = LineBot::Client.pack(sections)
      groups.each { |group| @line.push_texts(group.group_id, texts) }
      groups.size
    end

    def message
      sections.join("\n\n")
    end

    def sections
      [day_section, month_section, level_section, age_section, product_section]
    end

    # 網頁最上面的「重點摘要」：從下面各段的數字用固定規則整理（不打 AI，AI 暫停時也能看）。
    # 只放網頁，不發 LINE（sections 不變，charts 的位置編號也不受影響）。
    def summary
      [summary_title, *summary_lines.map { |line| "・#{line}" }].join("\n")
    end

    # 摘要下面的「下一步行動」：照數字套固定規則，指出該做什麼、對哪一群人、看哪一頁（不指名到人，
    # 要點名客人看訂單簡報手寫的行動和 CRM 今日待辦）。依急迫排序，最多 4 條。只放網頁。
    def actions
      list = [drop_action, vip_action, new_customer_action, month_action].compact.first(4)
      list = ["數字都在正常範圍，照原本的名單和活動計畫走"] if list.empty?
      ["👉 #{short_range} 下一步行動", *list.each_with_index.map { |a, i| "#{i + 1}. #{a}" }].join("\n")
    end

    # 這幾天都沒有訂單（還沒匯入）
    def empty? = @days.all? { |date| totals[date].empty? }

    def multi_day? = @days.count > 1

    # 多天時網頁上 sections 旁邊畫的直條圖（x 軸＝每一天）；一天時不畫。
    # key 對應 sections 的位置（0 訂單、2 卡別、3 年齡層、4 熱銷），stacked：疊起來是當天營收
    def charts
      return {} unless multi_day?

      labels = @days.map { |date| day_label(date) }
      by_day = ->(&block) { @days.map { |date| block.call(rows_on(date)).round } }
      # 舊客依卡別、新客一類（同文字）；未分級只有有人時才畫
      # slot＝固定顏色位置：同一個卡別／年齡層換日期也是同一個顏色
      level_series = (LEVELS + ["未分級"]).each_with_index.map do |level, i|
        { name: level, slot: i, data: by_day.call { |rs| amount(old_rows(rs).select { |r| level_of(r) == level }) } }
      end
      level_series.reject! { |s| s[:name] == "未分級" && s[:data].none?(&:positive?) }
      level_series << { name: "新客", slot: LEVELS.size + 1, data: by_day.call { |rs| amount(rs.select(&:new_customer?)) } }
      age_series = AGE_BANDS.each_with_index.filter_map do |band, i|
        data = by_day.call { |rs| amount(rs.select { |r| age_band(customer(r.email)[:birthdate]) == band }) }
        { name: band, slot: i, data: data } if data.any?(&:positive?)
      end

      { 0 => { title: "每天營收（舊客／新客）", unit: "$", stacked: true, labels: labels,
               series: [{ name: "舊客", data: by_day.call { |rs| amount(old_rows(rs)) } },
                        { name: "新客", data: by_day.call { |rs| amount(rs.select(&:new_customer?)) } }] },
        2 => { title: "每天各卡別營收", unit: "$", stacked: true, labels: labels, series: level_series },
        3 => { title: "每天各年齡層營收", unit: "$", stacked: true, labels: labels, series: age_series },
        4 => { title: "熱銷商品每天賣出個數", unit: "個", stacked: false, labels: labels, series: product_chart_series } }
    end

    private

    # 卡別、年齡層要每個人的資料，只為要報的這幾天（通常 1 天、星期一 3 天）建 Report
    def reports
      @reports ||= @days.to_h { |date| [date, OrderBrief::Report.new(date)] }
    end

    def rows_on(date) = reports[date].rows

    def rows
      @rows ||= @days.flat_map { |date| rows_on(date) }
    end

    # 每天的合計（當月累計）；不逐天建 Report，否則月底一次載入 30 份完整購買歷史會 OOM
    def totals
      @totals ||= OrderBrief::DailyTotals.new(@day.beginning_of_month.then { |m| [m, @days.first].min }..@day)
    end

    # 多天時不加總：每一天各一段（標題列一次，底下每天一塊）
    # mark：日期後面加的標記（例如當天達標 ✅）
    def per_day(title, mark: nil)
      return [title, *yield(rows_on(@day), @day)].join("\n") unless multi_day?

      blocks = @days.map { |date| ["#{day_label(date)}#{mark&.call(rows_on(date))}", *yield(rows_on(date), date)].join("\n") }
      ([title] + blocks).join("\n\n")
    end

    def old_rows(rs) = rs.reject(&:new_customer?)
    def level_of(row) = LEVELS.include?(customer(row.email)[:level]) ? customer(row.email)[:level] : "未分級"

    # ---- 1. 訂單數量 ----

    def day_section
      per_day("📊 #{range_label} SL 訂單", mark: ->(rs) { amount(rs) >= DAILY_TARGET ? " ✅" : " ❌" }) do |rs|
        new_rows, old = rs.partition(&:new_customer?)
        ["訂單 #{order_count(rs)} 單｜營收 #{money(amount(rs))}#{avg(rs)}",
         "舊客 #{stat(old)}#{avg(old)}",
         "新客 #{stat(new_rows)}#{avg(new_rows)}"]
      end
    end

    # ---- 2. 當月累計 ----

    # 只放累計；每天的明細看 /daily_dashboard（每天發都重複，手機上太長）
    def month_section
      days = (@day.beginning_of_month..@day).map { |date| totals[date] }
      total = days.sum(&:amount)
      met = days.count { |t| t.amount >= DAILY_TARGET }

      ["📅 #{@day.month} 月累計（#{md(@day.beginning_of_month)}–#{md(@day)}）",
       "#{money(total)}｜#{days.size} 天中 #{met} 天達標",
       "日均 #{money(total / days.size)}（日目標 #{money(DAILY_TARGET)}）",
       "舊客 #{money(days.sum(&:old_amount))}｜新客 #{money(days.sum(&:new_amount))}"].join("\n")
    end

    # ---- 3. 卡別、年齡層 ----

    # 舊客依目前卡別，新客另外一行（同 /daily_dashboard）
    def level_section
      per_day("👑 #{short_range} 購買卡別") do |rs|
        new_rows, old = rs.partition(&:new_customer?)
        lines = LEVELS.map do |level|
          ls = old.select { |r| customer(r.email)[:level] == level }
          "#{level} #{ls.any? ? "#{stat(ls)}#{avg(ls)}" : '0 人'}"
        end
        others = old.reject { |r| LEVELS.include?(customer(r.email)[:level]) }
        lines << "未分級 #{stat(others)}#{avg(others)}" if others.any?
        lines << "新客 #{stat(new_rows)}#{avg(new_rows)}"
      end
    end

    def age_section
      per_day("🎂 #{short_range} 年齡層") do |rs|
        groups = rs.group_by { |r| age_band(customer(r.email)[:birthdate]) }
        AGE_BANDS.filter_map { |band| (gs = groups[band]) && "#{band} #{stat(gs)}#{avg(gs)}" }
      end
    end

    # ---- 4. 熱銷商品 ----

    # 依數量排序；營業額用各行 checkout_amount，占比是占當天營收（同 /daily_dashboard「昨日主力商品」）
    def product_section
      per_day("🔥 #{short_range} 熱銷商品") do |rs, date|
        total = amount(rs)
        top_products(date).each_with_index.flat_map do |(name, qty, orders, revenue), i|
          share = total.positive? ? (revenue.to_f / total * 100).round(1) : 0
          ["#{i + 1}. #{name}", "  #{qty.to_i} 個／#{orders} 單｜#{money(revenue)}（#{share}%）"]
        end
      end
    end

    def top_products(date)
      (product_stats[date] || []).first(TOP_PRODUCTS)
    end

    # { date => [[品名, 數量, 單數, 營業額], ...] }，每天依數量、營業額多到少
    def product_stats
      @product_stats ||= ShoplineOrder.where(payment_status: "已付款")
                                      .where("order_date::date BETWEEN ? AND ?", @days.first, @days.last)
                                      .where.not(product_name: [nil, ""])
                                      .group(Arel.sql("order_date::date"), Arel.sql("trim(product_name)"))
                                      .pluck(Arel.sql("order_date::date"), Arel.sql("trim(product_name)"), Arel.sql("SUM(COALESCE(quantity, 1))"),
                                             Arel.sql("COUNT(DISTINCT order_number)"), Arel.sql("SUM(COALESCE(checkout_amount, 0))"))
                                      .group_by { |date, *| date.to_date }
                                      .transform_values { |list| list.map { |_, *r| r }.sort_by { |_, qty, _, rev| [-qty.to_i, -rev.to_f] } }
    end

    # 每天前 5 名的聯集，依這幾天賣出個數排序，最多 8 個（顏色只有 8 個）
    def product_chart_series
      qty = Hash.new { |h, k| h[k] = Hash.new(0) }
      product_stats.each { |date, list| list.each { |name, q, *| qty[name][date] = q.to_i } }
      names = @days.flat_map { |date| top_products(date).map(&:first) }.uniq
      names.sort_by { |n| -qty[n].values.sum }.first(8).map { |n| { name: n, data: @days.map { |d| qty[n][d] } } }
    end

    # ---- 0. 重點摘要 ----

    def summary_title = "📝 #{short_range} 重點摘要"

    def summary_lines
      [revenue_line, extremes_line, customer_mix_line, level_line, age_line, product_line, month_line].compact
    end

    def range_amount(days = @days) = days.sum { |date| amount(rows_on(date)) }

    # 上週同一段（每天往前 7 天），星期幾對得上，週末跟週末比
    def last_week_days = (@days.first - 7)..(@days.last - 7)

    def last_week
      @last_week ||= OrderBrief::DailyTotals.new(last_week_days).then { |t| last_week_days.map { |d| t[d] } }
    end

    def revenue_line
      total = range_amount
      met = @days.count { |date| amount(rows_on(date)) >= DAILY_TARGET }
      head = if multi_day?
               "#{@days.count} 天營收 #{money(total)}，#{met} 天達標，日均 #{money(total / @days.count)}（日目標 #{money(DAILY_TARGET)}）"
             else
               gap = DAILY_TARGET - total
               "營收 #{money(total)}，#{gap.positive? ? "差 #{money(gap)} 沒達標" : '有達標'}（日目標 #{money(DAILY_TARGET)}）"
             end
      prev = last_week.sum(&:amount)
      return head unless prev.positive?

      "#{head}；比#{last_week_name}（#{last_week_label}）#{money(prev)}#{change(total, prev)}"
    end

    def extremes_line
      return unless multi_day?

      by_day = @days.map { |date| [date, amount(rows_on(date))] }
      high, low = by_day.max_by(&:last), by_day.min_by(&:last)
      return if high.last == low.last

      "最高 #{day_label(high.first)} #{money(high.last)}，最低 #{day_label(low.first)} #{money(low.last)}"
    end

    def customer_mix_line
      new_rows, old = rows.partition(&:new_customer?)
      total = amount(rows)
      return unless total.positive?

      line = "新客 #{new_rows.map(&:email).uniq.size} 人 #{money(amount(new_rows))}，佔 #{pct(amount(new_rows), total)}"
      prev_total = last_week.sum(&:amount)
      line += "（#{last_week_name} #{pct(last_week.sum(&:new_amount), prev_total)}）" if prev_total.positive?
      if order_count(new_rows).positive? && order_count(old).positive?
        line += "；客單價新客 #{money(amount(new_rows) / order_count(new_rows))}、舊客 #{money(amount(old) / order_count(old))}"
      end
      line
    end

    def level_line
      total = amount(rows)
      by_level = old_rows(rows).group_by { |r| level_of(r) }.transform_values { |rs| amount(rs) }
      top = by_level.max_by(&:last)
      return unless top && total.positive?

      line = "舊客裡#{top.first}營收最多，#{money(top.last)}，佔總營收 #{pct(top.last, total)}"
      no_vip = @days.select { |date| old_rows(rows_on(date)).none? { |r| %w[黑卡 金卡].include?(level_of(r)) } && rows_on(date).any? }
      line += "；#{no_vip.map { |d| md(d) }.join('、')} 沒有黑卡、金卡下單" if no_vip.any?
      line
    end

    def age_line
      total = amount(rows)
      by_band = rows.group_by { |r| age_band(customer(r.email)[:birthdate]) }.except("未知").transform_values { |rs| amount(rs) }
      return if by_band.empty? || !total.positive?

      first, second = by_band.sort_by { |_, v| -v }.first(2)
      line = "#{first.first} 歲營收最多，佔 #{pct(first.last, total)}"
      line += "，其次 #{second.first} 歲 #{pct(second.last, total)}" if second
      line
    end

    # 依營收（不是個數）排：熱銷段是看個數，這裡補「哪個商品賺最多」
    def product_line
      revenue = Hash.new(0.0)
      @days.each { |date| (product_stats[date] || []).each { |name, _, _, rev| revenue[name] += rev.to_f } }
      total = revenue.values.sum
      return unless total.positive?

      top = revenue.sort_by { |_, v| -v }.first(3).map { |name, v| "#{name} #{money(v)}（#{pct(v, total)}）" }
      "營收最高的商品：#{top.join('、')}"
    end

    def month_line
      days = (@day.beginning_of_month..@day).map { |date| totals[date] }
      total = days.sum(&:amount)
      return unless total.positive?

      daily = total / days.size
      month_days = @day.end_of_month.day
      line = "#{@day.month} 月累計 #{money(total)}，日均 #{money(daily)}，是日目標的 #{(daily / DAILY_TARGET).round(1)} 倍"
      line += "；照這個速度整月約 #{money(daily * month_days)}" if @day < @day.end_of_month
      line
    end

    # ---- 0-1. 下一步行動（規則）----

    DROP_ALERT = 0.15        # 營收比上週同期少超過 15%
    NEW_SHARE_ALERT = 5      # 新客佔比比上週同期少超過 5 個百分點
    LIST_GAP_DAYS = 3        # 超過 3 天沒傳人工名單
    VIP_IDLE_DAYS = 60       # 黑卡、金卡超過 60 天沒買

    def drop_action
      prev = last_week.sum(&:amount)
      total = range_amount
      return unless prev.positive? && total < prev * (1 - DROP_ALERT)

      line = "營收比#{last_week_name}少 #{((prev - total) / prev * 100).round}%"
      last_sent = MessageList.manual.where("sent_on <= ?", @day).maximum(:sent_on)
      if last_sent.nil? || (@day - last_sent).to_i >= LIST_GAP_DAYS
        gap = last_sent ? "最後一份人工名單是 #{md(last_sent)} 傳的，已經 #{(@day - last_sent).to_i} 天沒傳" : "最近沒有傳人工名單"
        "#{line}，#{gap} → 排下一份回購名單（逾期 30 天內＋14 天內到期的人），到訊息名單頁建好再傳"
      else
        "#{line}，#{md(last_sent)} 才傳過名單 → 先到訊息名單頁看那份的回購人數，再決定要不要補傳"
      end
    end

    def vip_action
      no_vip = @days.select { |date| rows_on(date).any? && old_rows(rows_on(date)).none? { |r| %w[黑卡 金卡].include?(level_of(r)) } }
      return if no_vip.empty?

      idle = idle_vip_count
      "#{no_vip.map { |d| md(d) }.join('、')} 沒有黑卡、金卡下單 → 黑金卡有 #{idle} 人超過 #{VIP_IDLE_DAYS} 天沒買，從裡面挑回購到期的人傳回購名單（黑金卡回購率最高，先顧住）"
    end

    def new_customer_action
      new_rows = rows.select(&:new_customer?)
      count = new_rows.map(&:email).uniq.size
      prev_total = last_week.sum(&:amount)
      now_share = amount(rows).positive? ? amount(new_rows) / amount(rows) * 100 : 0
      prev_share = prev_total.positive? ? last_week.sum(&:new_amount) / prev_total * 100 : nil

      if count.zero?
        "沒有新客 → 看廣告後台這幾天有沒有停投或素材疲乏"
      elsif prev_share && prev_share - now_share > NEW_SHARE_ALERT
        "新客佔比從 #{prev_share.round}% 掉到 #{now_share.round}% → 看廣告後台這幾天的新客成本和素材；#{count} 位新客照「CRM 今日待辦」3 天內歡迎＋說明怎麼吃，讓第一單吃完會回來"
      else
        "#{count} 位新客 → 照「CRM 今日待辦」3 天內歡迎＋說明怎麼吃，讓第一單吃完會回來"
      end
    end

    def month_action
      days = (@day.beginning_of_month..@day).map { |date| totals[date] }
      total = days.sum(&:amount)
      target = DAILY_TARGET * @day.end_of_month.day
      left = (@day.end_of_month - @day).to_i
      return if total >= target || left.zero?
      return if (target - total) / left <= total / days.size # 照目前日均就會達標，不用提醒

      "#{@day.month} 月目標 #{money(target)} 還差 #{money(target - total)}，剩 #{left} 天每天要 #{money((target - total) / left)}（目前日均 #{money(total / days.size)}）→ 剩下的天數優先推大組數方案、補傳回購名單"
    end

    # 黑卡、金卡（目前卡別）裡，最後一張已付款單在 VIP_IDLE_DAYS 天以前的人數
    def idle_vip_count
      emails = ShoplineCustomer.where(membership_level: %w[黑卡 金卡]).where.not(email: [nil, ""]).distinct.pluck(Arel.sql("lower(trim(email))"))
      return 0 if emails.empty?

      last = ShoplineOrder.where(payment_status: "已付款").where("order_date::date <= ?", @day)
                          .where("lower(trim(email)) IN (?)", emails)
                          .group(Arel.sql("lower(trim(email))")).maximum(Arel.sql("order_date::date"))
      emails.count { |em| (d = last[em]) && d.to_date < @day - VIP_IDLE_DAYS }
    end

    def last_week_name = multi_day? ? "上週同期" : "上週同一天"

    def last_week_label
      d = last_week_days
      d.count > 1 ? "#{md(d.first)}–#{md(d.last)}" : md(d.first)
    end

    def pct(part, total) = total.to_f.positive? ? "#{(part.to_f / total * 100).round}%" : "0%"

    def change(now, before)
      diff = ((now - before) / before * 100).round
      diff.zero? ? "，差不多" : "，#{diff.positive? ? '多' : '少'} #{diff.abs}%"
    end

    # ---- 共用 ----

    def customer(email)
      @customers ||= ShoplineCustomer.where("lower(trim(email)) IN (?)", rows.map(&:email).uniq)
                                     .pluck(Arel.sql("lower(trim(email))"), :membership_level, :birthdate)
                                     .each_with_object({}) { |(em, level, birthdate), h| h[em] ||= { level: level.presence, birthdate: birthdate } }
      @customers.fetch(email, {})
    end

    def age_band(birthdate)
      return "未知" unless birthdate

      case @day.year - birthdate.year
      when 0..19 then "20以下"
      when 20..29 then "20-29"
      when 30..39 then "30-39"
      when 40..49 then "40-49"
      when 50..59 then "50-59"
      else "60+"
      end
    end

    # 好幾天合併時同一個人可能出現在不同天，人數用 email 去重
    def stat(rs) = "#{rs.map(&:email).uniq.size}人/#{order_count(rs)}單 #{money(amount(rs))}"
    def avg(rs) = order_count(rs).positive? ? "（均 #{money(amount(rs) / order_count(rs))}）" : ""
    def amount(rs) = rs.sum(&:amount)
    def order_count(rs) = rs.sum { |r| r.orders.size }
    def day_label(date) = "#{md(date)}（#{WEEKDAYS[date.wday]}）"
    def range_label = @days.count > 1 ? "#{day_label(@days.first)}–#{day_label(@days.last)}" : day_label(@day)
    def short_range = @days.count > 1 ? "#{md(@days.first)}–#{md(@days.last)}" : md(@day)
    def md(date) = "#{date.month}/#{date.day}"
    def money(x) = "$#{ActiveSupport::NumberHelper.number_to_delimited(x.round)}"
  end
end

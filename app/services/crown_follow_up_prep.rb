# frozen_string_literal: true

# 皇冠會員跟進前的準備資料（維護人員不用自己翻訂單）：
#   usual    平常固定買什麼、多久補一次（同一品項買過 2 次以上才算）
#   runout   最近買的品項（最多 5 個），依那次的瓶數推估什麼時候吃完（CrmRepurchaseCycleConfig 的回購週期）
#   cycle    客人自己的補貨週期（相鄰兩張單隔幾天的中位數）
#   suggest  「暫時沒回覆」建議的下次跟進日：上一單＋自己的補貨週期；已經過了就 7 天後
#   messages 最近 3 則 IG 私訊（IG 欄位不像帳號時是 nil）
#   last_order_on 最近一次下單日（用來提示「上次聯絡後又下單了」）
class CrownFollowUpPrep
  TZ = "Asia/Taipei"
  ADDON_DAYS = 3         # 隔不到 3 天的同品項視為加購，不算一次補貨
  RUNOUT_LOOKBACK = 400  # 超過這麼久沒買的品項不推估吃完日
  MAX_RUNOUT_DAYS = 365
  RUNOUT_SHOW = 5
  NO_HISTORY_DAYS = 14
  OVERDUE_RETRY_DAYS = 7

  Item = Struct.new(:date, :name, :qty, keyword_init: true)

  def self.call(customers, today:) = new(customers, today).call

  def initialize(customers, today)
    @customers = customers.compact
    @today = today
  end

  # { customer_id => { usual:, runout:, cycle:, suggest:, messages:, last_order_on: } }
  def call
    return {} if @customers.empty?

    items = load_items
    msgs = load_messages
    matchers = CrmProduct.substring_matchers
    labels = CrmProduct.where(key: matchers.keys).pluck(:key, :label).to_h
    medians = CrmRepurchaseCycleConfig.order(:bottle_count).pluck(:product_key, :bottle_count, :median_days)
                                      .group_by(&:first).transform_values { |rs| rs.to_h { |_, b, d| [b, d] } }

    @customers.to_h do |c|
      rows = items[c.id] || []
      dates = rows.map(&:date).uniq.sort
      cycle = median(gaps(dates))
      by_product = group_by_product(rows, matchers)
      [c.id, {
        usual: usual(by_product, labels),
        runout: runout(by_product, labels, medians),
        cycle: cycle,
        suggest: suggest(dates.last, cycle),
        messages: (ig = normalize_ig(c.instagram_account)) ? (msgs[ig] || []) : nil,
        ig: ig,
        last_order_on: dates.last
      }]
    end
  end

  private

  def load_items
    sql = <<~SQL
      SELECT DISTINCT ON (order_number, product_name, quantity)
             shopline_customer_id, (order_date AT TIME ZONE 'UTC' AT TIME ZONE :tz)::date d, product_name, quantity
      FROM shopline_orders
      WHERE payment_status = '已付款' AND shopline_customer_id IN (:ids)
        AND order_number IS NOT NULL AND order_number <> '' AND product_name IS NOT NULL
    SQL
    rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql([sql, { tz: TZ, ids: @customers.map(&:id) }]))
    rows.group_by { |r| r[0].to_i }.transform_values do |rs|
      rs.map { |_, d, name, qty| Item.new(date: Date.parse(d.to_s), name: name.to_s, qty: [qty.to_i, 1].max) }
    end
  end

  def load_messages
    names = @customers.filter_map { |c| normalize_ig(c.instagram_account) }.uniq
    return {} if names.empty?

    sql = <<~SQL
      SELECT * FROM (
        SELECT lower(c.customer_username) u, COALESCE(m.sent_at, m.created_at) t, m.from_customer, m.text, m.media_kind, m.media_url, m.media_link,
               row_number() OVER (PARTITION BY lower(c.customer_username) ORDER BY COALESCE(m.sent_at, m.created_at) DESC) rn
        FROM ig_conversations c JOIN ig_messages m ON m.ig_conversation_id = c.id
        WHERE lower(c.customer_username) IN (:names)
      ) x WHERE rn <= 3 ORDER BY u, t
    SQL
    rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql([sql, { names: names }]))
    rows.group_by(&:first).transform_values do |rs|
      rs.map do |_, t, from_customer, text, kind, url, link, _|
        { at: Time.find_zone("UTC").parse(t.to_s).in_time_zone(TZ), from_customer: ActiveModel::Type::Boolean.new.cast(from_customer), text: text.to_s,
          media_kind: kind, media_url: url, media_link: link }
      end
    end
  end

  # IG 欄位常填成 Email、「無」或整串網址：只留像帳號的
  def normalize_ig(raw)
    s = raw.to_s.strip.downcase.sub(%r{\Ahttps?://(www\.)?instagram\.com/}, "").delete_prefix("@").delete_suffix("/")
    s.match?(/\A[a-z0-9._]{2,30}\z/) ? s : nil
  end

  # { product_key => { 日期 => 瓶數 } }；組合品（一個品名對到兩種以上產品）不算
  def group_by_product(rows, matchers)
    rows.each_with_object(Hash.new { |h, k| h[k] = Hash.new(0) }) do |it, acc|
      keys = matchers.select { |_k, subs| subs.any? { |s| it.name.include?(s) } }.keys
      next unless keys.size == 1

      _, n, gift = OrderBrief::Report.parse(it.name)
      acc[keys.first][it.date] += (n.positive? ? n + gift : 1) * it.qty
    end
  end

  def usual(by_product, labels)
    by_product.filter_map do |key, per_day|
      dates = per_day.keys.sort
      buys = dates.size - gaps(dates, keep_addon: true).count { |g| g < ADDON_DAYS }
      next if buys < 2

      { label: labels[key] || key, times: buys, every: median(gaps(dates)) }
    end.sort_by { |u| -u[:times] }.first(3)
  end

  # 最近買的品項（最多 RUNOUT_SHOW 個，同一天買的瓶數多的在前），各自依那次的瓶數推估吃完日
  def runout(by_product, labels, medians)
    by_product.filter_map do |key, per_day|
      last_on = per_day.keys.max
      next if (@today - last_on).to_i > RUNOUT_LOOKBACK

      bottles = per_day[last_on]
      days = expected_days(medians[key] || {}, bottles)
      next unless days

      { label: labels[key] || key, bought_on: last_on, bottles: bottles, runout_on: last_on + days }
    end.sort_by { |r| [r[:bought_on], r[:bottles]] }.reverse.first(RUNOUT_SHOW)
  end

  # 設定表內的瓶數照原本內插；買得比設定表最大瓶數還多，就照最大那級的速度往上推（最多 MAX_RUNOUT_DAYS）
  def expected_days(table, bottles)
    return nil if table.empty?

    top = table.keys.max
    return CrmRepurchaseCycleConfig.interpolate(table, bottles) if bottles <= top

    [(table[top] * bottles.to_f / top).round, MAX_RUNOUT_DAYS].min
  end

  def suggest(last_on, cycle)
    return @today + NO_HISTORY_DAYS unless last_on && cycle

    due = last_on + cycle
    due > @today + 2 ? due : @today + OVERDUE_RETRY_DAYS
  end

  # 相鄰日期隔幾天；預設去掉加購（< ADDON_DAYS）
  def gaps(dates, keep_addon: false)
    g = dates.each_cons(2).map { |a, b| (b - a).to_i }
    keep_addon ? g : g.select { |x| x >= ADDON_DAYS }
  end

  def median(arr)
    return nil if arr.empty?

    s = arr.sort
    mid = s.size / 2
    (s.size.odd? ? s[mid] : (s[mid - 1] + s[mid]) / 2.0).round
  end
end

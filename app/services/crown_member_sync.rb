# frozen_string_literal: true

# 重算皇冠會員（規則見 CrownMember）。每次匯入訂單後跑（ImportPaidOrdersJob），也可以 rake crown:sync。
# 看全部訂單歷史；曾經拿過皇冠的人都留一列，取消只把 tier 清空。
#   回傳 { diamond:, gold:, lapsed:, changes: [[customer_id, 原等級, 新等級]…] }
class CrownMemberSync
  TZ = "Asia/Taipei"

  def self.call(today: Time.current.in_time_zone(TZ).to_date) = new(today).call

  # 一個月滿鑽石門檻的 2 倍（$60,000）就算鑽石連續 2 個月（2026-12-29 起正式規則）
  # gold_single_month: true＝試算「一個月滿 $40,000 也算黃金」，只給試算頁用，不寫資料庫
  def initialize(today, gold_single_month: false)
    @today = today
    @gold_single_month = gold_single_month
    @current = today.beginning_of_month
  end

  def call
    before = CrownMember.pluck(:shopline_customer_id, :tier, :previous_tier, :tier_changed_on).to_h { |id, *rest| [id, rest] }
    now = Time.current
    changes = []
    records = build_rows.map do |cid, row|
      old_tier, prev, changed_on = before[cid]
      if before.key?(cid) ? old_tier != row[:tier] : row[:tier]
        changes << [cid, old_tier, row[:tier]]
        prev, changed_on = old_tier, @today
      end
      row.merge(shopline_customer_id: cid, previous_tier: prev, tier_changed_on: changed_on, created_at: now, updated_at: now)
    end

    if records.any?
      CrownMember.upsert_all(records, unique_by: :shopline_customer_id,
                             update_only: records.first.keys - %i[shopline_customer_id created_at updated_at])
    end
    counts = CrownMember.group(:tier).count
    { diamond: counts["diamond"].to_i, gold: counts["gold"].to_i, lapsed: counts[nil].to_i, changes: changes }
  end

  # { customer_id => 欄位 }，只回傳曾經拿過皇冠（黃金標準連續 2 個月，或單月滿鑽石 2 倍）的人
  def build_rows
    monthly.each_with_object({}) do |(cid, month_amts), out|
      gold_list = month_amts.map(&:first)
      diamond_list = month_amts.select { |_, a| a >= CrownMember::DIAMOND_THRESHOLD }.map(&:first)
      gold_big = @gold_single_month ? month_amts.select { |_, a| a >= CrownMember::GOLD_THRESHOLD * 2 }.map(&:first) : []
      diamond_big = month_amts.select { |_, a| a >= CrownMember::DIAMOND_SINGLE_MONTH }.map(&:first)
      g = status(gold_list, gold_big)
      d = status(diamond_list, diamond_big)
      next unless g[:ever] || d[:ever]

      tier = if d[:active] then "diamond" elsif g[:active] then "gold" end
      cur = tier == "diamond" ? d : g
      missed_from = (tier == "diamond" ? diamond_list : gold_list).last

      out[cid] = {
        tier: tier,
        streak: tier && cur[:streak],
        since_month: tier && cur[:since],
        best_tier: d[:ever] ? "diamond" : "gold",
        gold_months: gold_list.map { |m| ym(m) },
        diamond_months: diamond_list.map { |m| ym(m) },
        gold_longest: g[:longest],
        diamond_longest: d[:longest].to_i,
        gold_last_month: gold_list.last,
        diamond_last_month: diamond_list.last,
        missed_months: months_after(missed_from).map { |m| ym(m) }
      }
    end
  end

  private

  # { customer_id => [[月初, 金額]…] }，只留每月 ≥ 黃金門檻的月份，到本月為止
  def monthly
    sql = <<~SQL
      WITH o AS (
        SELECT shopline_customer_id cid, order_number, MIN(order_date) d, MAX(total_amount) amt
        FROM shopline_orders
        WHERE payment_status = '已付款' AND shopline_customer_id IS NOT NULL
          AND order_number IS NOT NULL AND order_number <> ''
        GROUP BY 1, 2
      ), m AS (
        SELECT cid, date_trunc('month', d AT TIME ZONE 'UTC' AT TIME ZONE :tz)::date m, SUM(amt) amt
        FROM o GROUP BY 1, 2
      )
      SELECT cid, m, amt FROM m WHERE amt >= :threshold AND m <= :current ORDER BY cid, m
    SQL
    rows = ActiveRecord::Base.connection.select_rows(
      ActiveRecord::Base.sanitize_sql([sql, { tz: TZ, threshold: CrownMember::GOLD_THRESHOLD, current: @current }])
    )
    rows.group_by(&:first).transform_keys(&:to_i).transform_values do |rs|
      rs.map { |_, m, amt| [Date.parse(m.to_s), amt.to_f] }
    end
  end

  # 一種等級的狀態：ever 曾經連續 2 個月、active 目前有效、streak 這段最長連續、since 這段起始、longest 全歷史最長
  # big：一個月就買足兩個月門檻的月份（試算新規則用），含這種月份的一段也算達到連續 2 個月
  def status(months, big = [])
    all_runs = consecutive_runs(months)
    ok = ->(r) { r.size >= CrownMember::MIN_STREAK || (r & big).any? }
    return { ever: false, active: false, longest: all_runs.map(&:size).max.to_i } unless all_runs.any?(&ok)

    chain = latest_chain(months)
    runs = consecutive_runs(chain)
    best = runs.select(&ok).max_by(&:size) || runs.max_by(&:size)
    active = ok.call(best) && gap(chain.last, @current) < CrownMember::GRACE_MONTHS
    { ever: true, active: active, streak: best.size,
      since: runs.find(&ok)&.first, longest: all_runs.map(&:size).max }
  end

  # 從最新往回找，達標月份之間空了 GRACE 個以上整月就斷開
  def latest_chain(months)
    chain = []
    months.reverse_each do |m|
      break if chain.any? && gap(m, chain.first) >= CrownMember::GRACE_MONTHS

      chain.unshift(m)
    end
    chain
  end

  def consecutive_runs(months) = months.slice_when { |a, b| (a >> 1) != b }.to_a

  # 最後達標月之後到本月（含）的月份
  def months_after(last)
    return [] unless last

    out = []
    m = last >> 1
    while m <= @current
      out << m
      m >>= 1
    end
    out
  end

  # a 到 b 中間隔了幾個整月（相鄰＝0）
  def gap(a, b) = (b.year * 12 + b.month) - (a.year * 12 + a.month) - 1
  def ym(d) = d.strftime("%Y-%m")
end

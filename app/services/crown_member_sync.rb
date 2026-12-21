# frozen_string_literal: true

# 重算皇冠會員（規則見 CrownMember）。每次匯入訂單後跑（ImportPaidOrdersJob），也可以 rake crown:sync。
# 看最近 LOOKBACK_MONTHS 個月；同一位客人用 shopline_customer_id 算。
#   回傳 { active:, added: [id…], removed: [id…] }
class CrownMemberSync
  LOOKBACK_MONTHS = 13
  TZ = "Asia/Taipei"

  def self.call(today: Time.current.in_time_zone(TZ).to_date) = new(today).call

  def initialize(today)
    @today = today
    @current = today.beginning_of_month
  end

  def call
    rows = qualified_rows
    before = CrownMember.pluck(:shopline_customer_id)
    now = Time.current
    records = rows.map { |cid, chain| chain.merge(shopline_customer_id: cid, created_at: now, updated_at: now) }

    CrownMember.transaction do
      CrownMember.where.not(shopline_customer_id: rows.keys).delete_all
      CrownMember.upsert_all(records, unique_by: :shopline_customer_id, update_only: %i[streak months since_month last_month chain_amount]) if records.any?
    end
    { active: rows.size, added: rows.keys - before, removed: before - rows.keys }
  end

  # 每位客人每月消費 ≥ 門檻的月份 → 最新一段（中間沒有連續 GRACE 個整月沒達標）→ 有連續 ≥2 個月才上榜
  def qualified_rows
    monthly.group_by(&:first).each_with_object({}) do |(cid, ms), out|
      months = ms.map { |_, m, amt| [m, amt] }.sort_by(&:first)
      chain = latest_chain(months)
      next if chain.empty?
      next if gap(chain.last.first, @current) >= CrownMember::GRACE_MONTHS

      runs = consecutive_runs(chain.map(&:first))
      best = runs.max_by(&:size)
      next if best.size < CrownMember::MIN_STREAK

      first_run = runs.find { |r| r.size >= CrownMember::MIN_STREAK }
      out[cid] = {
        streak: best.size,
        months: chain.map { |m, _| m.strftime("%Y-%m") },
        since_month: first_run.first,
        last_month: chain.last.first,
        chain_amount: chain.sum { |_, a| a }
      }
    end
  end

  private

  def monthly
    from = (@current << (LOOKBACK_MONTHS - 1))
    sql = <<~SQL
      WITH o AS (
        SELECT shopline_customer_id cid, order_number, MIN(order_date) d, MAX(total_amount) amt
        FROM shopline_orders
        WHERE payment_status = '已付款' AND shopline_customer_id IS NOT NULL
          AND order_number IS NOT NULL AND order_number <> ''
          AND order_date >= :from
        GROUP BY 1, 2
      )
      SELECT cid, date_trunc('month', d AT TIME ZONE 'UTC' AT TIME ZONE :tz)::date m, SUM(amt)
      FROM o GROUP BY 1, 2 HAVING SUM(amt) >= :threshold
    SQL
    ActiveRecord::Base.connection.select_rows(
      ActiveRecord::Base.sanitize_sql([sql, { from: from.in_time_zone(TZ).beginning_of_day, tz: TZ, threshold: CrownMember::THRESHOLD }])
    ).map { |cid, m, amt| [cid.to_i, Date.parse(m.to_s), amt.to_f] }
  end

  # 從最新往回找，達標月份之間空了 GRACE 個以上整月就斷開
  def latest_chain(months)
    chain = []
    months.reverse_each do |m, amt|
      break if chain.any? && gap(m, chain.first.first) >= CrownMember::GRACE_MONTHS

      chain.unshift([m, amt])
    end
    chain
  end

  def consecutive_runs(months)
    months.slice_when { |a, b| (a >> 1) != b }.to_a
  end

  # a 到 b 中間隔了幾個整月（相鄰＝0）
  def gap(a, b) = (b.year * 12 + b.month) - (a.year * 12 + a.month) - 1
end

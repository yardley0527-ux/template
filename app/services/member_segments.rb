# frozen_string_literal: true

# 會員分群（照最後購買日分五段，每段同時看人數和過去累積消費）
#
# 口徑：
#   - 對象：有 Shopline ID 的正式會員（黑卡～一般會員），用 email 對訂單
#   - 只算已付款；整單金額取 total_amount 最大值，整張單都空白就用各行 checkout_amount 加總（同每月營運報表）
#   - 天數＝今天（台灣時間）減最後一次已付款訂單日
#   - 續卡門檻依官網「會員回饋制度」：一年內累積消費 白卡 5 萬／銀卡 10 萬／金卡 20 萬／黑卡 30 萬，會員期限自升等日起 365 天
#
# 全部在資料庫算完，只回傳彙總列（不把訂單載進記憶體）。
class MemberSegments
  LEVELS = %w[黑卡 金卡 銀卡 白卡 一般會員].freeze

  BANDS = [
    { key: "active", label: "活躍",   range: "0–90 天",    min: 0,   max: 90,  note: "剛買完，顧好下一單" },
    { key: "warn",   label: "警戒",   range: "91–180 天",  min: 91,  max: 180, note: "最該救：人還記得、產品差不多吃完" },
    { key: "silent", label: "沈默",   range: "181–365 天", min: 181, max: 365, note: "用回流方式找" },
    { key: "lost",   label: "流失",   range: "366–548 天", min: 366, max: 548, note: "預算少花" },
    { key: "pool",   label: "流失池", range: "超過 548 天", min: 549, max: nil, note: "另列，不算進經營中的會員" },
    { key: "never",  label: "從沒買過", range: "—",         min: nil, max: nil, note: "只註冊、沒有已付款訂單" }
  ].freeze

  RENEWAL = { "白卡" => 50_000, "銀卡" => 100_000, "金卡" => 200_000, "黑卡" => 300_000 }.freeze
  EXPIRY_WINDOW = 60

  # 五段分群頁用的結果，一天＋每次匯入只算一次（存 report_caches）。訂單／顧客名單匯入完也會先算好。
  def self.cached
    stamp = [Date.current, ImportRun.where(kind: "customers_report").maximum(:id),
             ImportRun.where(kind: "paid_orders_workbook").maximum(:id)].join("|")
    ReportCache.fetch("member_segments_v1", stamp) do
      s = new
      { cells: s.cells, monthly: s.monthly, expiring: s.expiring, today: s.today }
    end
  end

  def initialize(today: Date.current)
    @today = today
  end

  attr_reader :today

  # 每位會員一列：em, 卡別, 分段, 購買次數級距, 最後購買日, 訂單數, 累積消費
  def member_sql
    <<~SQL
      WITH per_order AS (
        SELECT lower(trim(email)) AS em, order_number, MAX(order_date)::date AS d,
               CASE WHEN MAX(total_amount) > 0 THEN MAX(total_amount) ELSE SUM(COALESCE(checkout_amount, 0)) END AS amt
        FROM shopline_orders
        WHERE payment_status = '已付款' AND COALESCE(email, '') <> ''
        GROUP BY 1, 2
      ), per_em AS (
        SELECT em, MAX(d) AS last_d, COUNT(*) AS n, SUM(amt) AS amt FROM per_order GROUP BY em
      ), mem AS (
        SELECT DISTINCT ON (lower(trim(email))) lower(trim(email)) AS em, membership_level AS lv
        FROM shopline_customers
        WHERE shopline_id IS NOT NULL AND membership_level IN (#{LEVELS.map { |l| q(l) }.join(',')})
              AND COALESCE(email, '') <> ''
        ORDER BY lower(trim(email)), updated_at DESC
      )
      SELECT mem.em, mem.lv,
             CASE WHEN p.last_d IS NULL THEN 'never'
                  WHEN #{d_sql} <= 90  THEN 'active'
                  WHEN #{d_sql} <= 180 THEN 'warn'
                  WHEN #{d_sql} <= 365 THEN 'silent'
                  WHEN #{d_sql} <= 548 THEN 'lost'
                  ELSE 'pool' END AS band,
             CASE WHEN COALESCE(p.n, 0) >= 2 THEN '2+' WHEN p.n = 1 THEN '1' ELSE '0' END AS pc,
             p.last_d, COALESCE(p.n, 0) AS orders, COALESCE(p.amt, 0) AS amt
      FROM mem LEFT JOIN per_em p ON p.em = mem.em
    SQL
  end

  # { [level, band_key, pc_bucket] => { n:, amt: } }，pc_bucket: "2+" / "1" / "0"
  def cells
    @cells ||= ActiveRecord::Base.connection.select_rows(
      "SELECT lv, band, pc, COUNT(*), SUM(amt) FROM (#{member_sql}) x GROUP BY 1, 2, 3"
    ).each_with_object({}) { |(lv, band, pc, n, amt), h| h[[lv, band, pc]] = { n: n.to_i, amt: amt.to_f.round } }
  end

  # 匯出用：符合條件的會員 { em => { band:, last_d:, orders:, amt: } }
  def members(level: nil, band: nil, pc: nil)
    conds = []
    conds << "lv = #{q(level)}" if level
    conds << "band = #{q(band)}" if band
    conds << "pc = #{q(pc)}" if pc
    where = conds.any? ? "WHERE #{conds.join(' AND ')}" : ""
    ActiveRecord::Base.connection.select_rows("SELECT em, band, last_d, orders, amt FROM (#{member_sql}) x #{where}")
      .to_h { |em, b, d, o, a| [em, { band: b, last_d: d, orders: o.to_i, amt: a.to_f.round }] }
  end

  def self.band(key)
    BANDS.find { |b| b[:key] == key }
  end

  def sum(level: nil, band: nil, pc: nil)
    cells.each_with_object({ n: 0, amt: 0 }) do |((lv, b, p), v), acc|
      next if level && Array(level).exclude?(lv)
      next if band && Array(band).exclude?(b)
      next if pc && Array(pc).exclude?(p)
      acc[:n] += v[:n]
      acc[:amt] += v[:amt]
    end
  end

  CARD_LEVELS = %w[黑卡 金卡 銀卡 白卡].freeze

  # 每月指標：月初的警戒段人數、當月救回人數與金額、升級／降級人數（一次查完所有月份）
  def monthly(months: 6)
    first = today.beginning_of_month << (months - 1)
    last  = today.beginning_of_month
    rows = ActiveRecord::Base.connection.select_rows(<<~SQL)
      WITH per_order AS (
        SELECT lower(trim(email)) AS em, order_number, MAX(order_date)::date AS d,
               CASE WHEN MAX(total_amount) > 0 THEN MAX(total_amount) ELSE SUM(COALESCE(checkout_amount, 0)) END AS amt
        FROM shopline_orders
        WHERE payment_status = '已付款' AND COALESCE(email, '') <> ''
        GROUP BY 1, 2
      ), mem AS (
        SELECT DISTINCT lower(trim(email)) AS em FROM shopline_customers
        WHERE shopline_id IS NOT NULL AND COALESCE(email, '') <> ''
      ), po AS (
        SELECT per_order.* FROM per_order JOIN mem USING (em)
      ), months AS (
        SELECT generate_series(#{q(first)}::date, #{q(last)}::date, interval '1 month')::date AS m
      ), last_before AS (
        SELECT months.m, po.em, MAX(po.d) AS last_d
        FROM months JOIN po ON po.d < months.m
        GROUP BY 1, 2
      ), warn AS (
        SELECT m, em FROM last_before WHERE m - last_d BETWEEN 91 AND 180
      ), back AS (
        SELECT w.m, w.em, SUM(po.amt) AS amt
        FROM warn w JOIN po ON po.em = w.em AND po.d >= w.m AND po.d < (w.m + interval '1 month')::date
        GROUP BY 1, 2
      )
      SELECT months.m,
             (SELECT COUNT(*) FROM warn WHERE warn.m = months.m),
             (SELECT COUNT(*) FROM back WHERE back.m = months.m),
             (SELECT COALESCE(SUM(amt), 0) FROM back WHERE back.m = months.m)
      FROM months ORDER BY 1
    SQL
    changes = MembershipLevelChange.where(changed_at: first.in_time_zone...(last >> 1).in_time_zone)
                                   .pluck(:changed_at, :direction)
    rows.map do |m, warn_n, back_n, back_amt|
      m = m.to_date
      ch = changes.select { |t, _| t.in_time_zone.to_date.beginning_of_month == m }.map(&:last).tally
      { month: m, warn_n: warn_n.to_i, back_n: back_n.to_i, back_amt: back_amt.to_f.round,
        up: ch["upgrade"].to_i, down: ch["downgrade"].to_i, partial: (m >> 1) > today }
    end
  end

  # 60 天內卡別到期：人數、已達續卡門檻人數（這一期＝到期日前 365 天到今天的累積消費）
  def expiring
    @expiring ||= begin
      rows = ActiveRecord::Base.connection.select_rows(<<~SQL)
        WITH c AS (
          SELECT DISTINCT ON (lower(trim(email))) lower(trim(email)) AS em, membership_level AS lv, membership_expiry_date AS exp
          FROM shopline_customers
          WHERE shopline_id IS NOT NULL AND membership_level IN ('黑卡','金卡','銀卡','白卡')
                AND membership_expiry_date BETWEEN #{q(today)} AND #{q(today + EXPIRY_WINDOW)}
                AND COALESCE(email, '') <> ''
          ORDER BY lower(trim(email)), updated_at DESC
        ), per_order AS (
          SELECT lower(trim(email)) AS em, order_number, MAX(order_date)::date AS d,
                 CASE WHEN MAX(total_amount) > 0 THEN MAX(total_amount) ELSE SUM(COALESCE(checkout_amount, 0)) END AS amt
          FROM shopline_orders
          WHERE payment_status = '已付款' AND lower(trim(email)) IN (SELECT em FROM c)
          GROUP BY 1, 2
        )
        SELECT c.lv, c.em, COALESCE(SUM(po.amt) FILTER (WHERE po.d > c.exp - 365), 0) AS spent
        FROM c LEFT JOIN per_order po ON po.em = c.em
        GROUP BY c.lv, c.em
      SQL
      CARD_LEVELS.map do |lv|
        mine = rows.select { |r| r[0] == lv }
        kept = mine.count { |r| r[2].to_f >= RENEWAL[lv] }
        { level: lv, threshold: RENEWAL[lv], n: mine.size, kept: kept }
      end
    end
  end

  private

  def d_sql
    "(#{q(today)}::date - p.last_d)"
  end

  def q(v)
    ActiveRecord::Base.connection.quote(v.to_s)
  end
end

# frozen_string_literal: true

# 每次匯入已付款訂單後，自動幫「購物金高依賴」的客人貼負向標籤（2026-12-09 翟婉鈞的條件）：
#   1. 最近一次消費折抵 50% 以上，而且
#   2. 現在超過 180 天沒消費，或那次是隔 180 天以上才回來買
# 貼了之後不進行銷名單、不主動聯絡，購物金到期照樣通知。貼標時也從還沒到傳送日的名單拿掉。
#
# 訂單資料沒有購物金欄位，折抵＝商品金額（checkout_amount × 數量）−實付，可能含折扣碼。
# 同一人常用好幾個 email 下單，所以用 IG 合併看消費紀錄。
#
# 同一張訂單只自動貼一次（留 section=negative_tag 的 CustomerEditLog）：
# 有人手動拿掉，要等客人又有新的一張符合條件的訂單才會再貼。
class NegativeTagSync
  TAG = "購物金高依賴"
  LOG_SECTION = "negative_tag"
  MIN_DAYS = 180
  MIN_SHARE = 0.5

  # dry_run: 只回傳符合的人，不寫資料
  def self.call(dry_run: false) = new.call(dry_run: dry_run)

  def call(dry_run: false)
    found = candidates
    return { matched: found, added: [], lists_removed: {} } if dry_run

    added = []
    customers = ShoplineCustomer.where("LOWER(TRIM(email)) IN (?)", found.map { |f| f[:email] }.presence || [""])
                                .includes(:customer_profile).group_by { |c| c.email.to_s.strip.downcase }
    found.each do |f|
      Array(customers[f[:email]]).each do |c|
        next if CustomerEditLog.where(customer_id: c.id, section: LOG_SECTION)
                               .exists?(["changes_json->'order'->>1 = ?", f[:order_number]])

        added << c if tag!(c, f)
      end
    end
    { matched: found, added: added.map { |c| c.full_name.presence || c.email }, lists_removed: remove_from_upcoming_lists(added) }
  end

  private

  def tag!(customer, found)
    profile = customer.customer_profile || CustomerProfile.new(shopline_customer_id: customer.id)
    was = profile.negative_tags
    CustomerProfile.transaction do
      profile.update!(negative_tags: was | [TAG])
      CustomerEditLog.create!(
        customer_id: customer.id, customer_name: customer.full_name, section: LOG_SECTION,
        changes_json: { "negative_tags" => [was, profile.negative_tags], "order" => [nil, found[:order_number]],
                        "credit_share" => [nil, "#{(found[:share] * 100).round}%"] }
      )
    end
    was.exclude?(TAG)
  end

  # 名單傳送日還沒到的才拿掉；已經傳過的留著，成效才算得對
  def remove_from_upcoming_lists(customers)
    return {} if customers.empty?

    igs = customers.filter_map { |c| MessageListBuilder.normalize_ig(c.instagram_account) }.select { |ig| real_ig?(ig) }
    emails = customers.map { |c| c.email.to_s.strip.downcase }
    emails |= ShoplineCustomer.where("LOWER(TRIM(instagram_account)) IN (?)", igs).pluck(:email).map { |e| e.to_s.strip.downcase } if igs.any?

    rows = MessageListRecipient.joins(:message_list).where("message_lists.sent_on > ?", Date.current)
                               .where("LOWER(TRIM(message_list_recipients.email)) IN (?)", emails.reject(&:blank?))
                               .pluck(:id, :message_list_id, :full_name)
    MessageListRecipient.where(id: rows.map(&:first)).delete_all
    rows.group_by { |_, list_id, _| list_id }.transform_values { |v| v.map(&:last) }
  end

  def real_ig?(ig) = ig.length >= 4 && ig.match?(/\A[a-z0-9._]+\z/) && %w[none null].exclude?(ig)

  # 先用 SQL 挑出每個人最近一張訂單疑似折抵過半的，再逐張去掉重複明細行確認
  def candidates
    rows = ActiveRecord::Base.connection.select_all(
      ActiveRecord::Base.sanitize_sql([SQL, { today: Date.current, share: MIN_SHARE, days: MIN_DAYS }])
    ).to_a
    lines = ShoplineOrder.where(order_number: rows.map { |r| r["order_number"] }, payment_status: "已付款")
                         .pluck(:order_number, :product_name, :quantity, :checkout_amount).group_by(&:first)

    rows.filter_map do |r|
      gross = unique_lines(lines[r["order_number"]]).sum { |_, _, qty, price| price.to_f * [qty.to_i, 1].max }
      next unless gross.positive?

      share = 1 - r["paid"].to_f / gross
      next if share < MIN_SHARE

      { email: r["email"], name: r["customer_name"], order_number: r["order_number"], ordered_on: r["ordered_on"].to_date,
        previous_on: r["previous_on"]&.to_date, paid: r["paid"].to_i, gross: gross.to_i, share: share }
    end
  end

  # 匯入資料裡同一個組合會成對出現，只算一行：「全能12」＋「全能12送1」、「代謝錠3薑黃4」＋「薑黃4代謝錠3」
  def unique_lines(lines)
    Array(lines).uniq { |_, name, qty, price| [name.to_s.sub(/送\d+\z/, "").chars.sort, qty, price] }
  end

  SQL = <<~SQL
    WITH ig AS (
      SELECT LOWER(TRIM(email)) AS email, MAX(REGEXP_REPLACE(LOWER(TRIM(instagram_account)), '^@', '')) AS ig
      FROM shopline_orders
      WHERE REGEXP_REPLACE(LOWER(TRIM(instagram_account)), '^@', '') ~ '^[a-z0-9._]{4,30}$'
        AND LOWER(TRIM(instagram_account)) NOT IN ('none', 'null')
      GROUP BY 1
    ), orders AS (
      SELECT order_number, MAX(LOWER(TRIM(email))) AS email, MAX(customer_name) AS customer_name,
             MIN(order_date)::date AS ordered_on, MAX(total_amount) AS paid,
             SUM(checkout_amount * GREATEST(quantity, 1)) AS gross
      FROM shopline_orders
      WHERE payment_status = '已付款' AND email IS NOT NULL AND TRIM(email) <> ''
      GROUP BY order_number
    ), ranked AS (
      SELECT o.*, LEAD(ordered_on) OVER w AS previous_on, ROW_NUMBER() OVER w AS rn
      FROM orders o LEFT JOIN ig USING (email)
      WINDOW w AS (PARTITION BY COALESCE(ig.ig, o.email) ORDER BY ordered_on DESC, order_number DESC)
    )
    SELECT * FROM ranked
    WHERE rn = 1 AND paid IS NOT NULL AND gross > 0 AND paid <= gross * (1 - :share)
      AND (CAST(:today AS date) - ordered_on > :days OR ordered_on - previous_on > :days)
  SQL
end

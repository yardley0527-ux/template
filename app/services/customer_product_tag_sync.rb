# frozen_string_literal: true

# 依已付款訂單，自動幫客人補上「購買過苼莛的產品」標籤（customer_profiles.shengting_product_tags）。
#
# 只「補」不「刪」：客人手動勾過的標籤完全不動，只把買過、但還沒勾的產品加進去。
# 12/21 起所有產品都自動補（原本只管 PDRN／冰晶蕃茄／肉鹼）。標籤文字沿用編輯頁選項
# （CustomerProfile::SHENGTING_PRODUCT_OPTIONS）；品名用正規表示式比對（不分大小寫）。
# 組合品（例：肉鹼1代謝錠1薑黃1清纖粉1）裡的每個產品都算買過。
# 惡意退貨處理過的客人（MaliciousReturnSync 會拿掉退貨產品標籤）不自動補，避免每次匯入加了又被拿掉。
# 客人用 shopline_customer_id 或 email 對訂單。
#
# idempotent：重複執行不會重複加標籤。客人若還沒有 customer_profiles 紀錄會先建立空白紀錄。
class CustomerProductTagSync
  RULES = {
    "代謝錠"   => "代謝",
    "全能"     => "全能",
    "薑黃"     => "薑黃",
    "膠原蛋白" => "膠原",
    "白藜蘆醇" => "白藜蘆醇",
    "蝦紅素"   => "蝦紅",
    "魚油"     => "魚油",
    "清纖粉"   => "清纖",
    "私密粉"   => "私密",
    "維DK鈣"   => "維D|DK",
    "益生菌"   => "益生菌",
    "穀胱甘肽" => "[穀榖]胱",
    "冰晶蕃茄" => "冰晶",
    "PDRN"     => "PDRN|鮭魚精華",
    "肉鹼"     => "肉鹼"
  }.freeze

  def self.call
    new.call
  end

  # => { "PDRN" => { profiles_created: n, tags_added: n }, ... }
  def call
    conn = ActiveRecord::Base.connection
    ActiveRecord::Base.transaction do
      RULES.each_with_object({}) do |(tag, pattern), result|
        buyers_sql = buyer_customer_ids_sql(conn, pattern)

        created = conn.exec_update(<<~SQL)
          INSERT INTO customer_profiles (shopline_customer_id, created_at, updated_at)
          SELECT b.id, NOW(), NOW() FROM (#{buyers_sql}) b
          WHERE NOT EXISTS (SELECT 1 FROM customer_profiles cp WHERE cp.shopline_customer_id = b.id)
        SQL

        added = conn.exec_update(<<~SQL)
          UPDATE customer_profiles
          SET shengting_product_tags = array_append(shengting_product_tags, #{conn.quote(tag)})
          WHERE shopline_customer_id IN (#{buyers_sql})
            AND NOT (#{conn.quote(tag)} = ANY(shengting_product_tags))
        SQL

        result[tag] = { profiles_created: created, tags_added: added }
      end
    end
  end

  private

  def buyer_customer_ids_sql(conn, pattern)
    re = conn.quote(pattern)
    <<~SQL.squish
      SELECT id FROM (
        SELECT so.shopline_customer_id AS id
        FROM shopline_orders so
        WHERE so.payment_status = '已付款' AND so.shopline_customer_id IS NOT NULL AND so.product_name ~* #{re}
        UNION
        SELECT sc.id
        FROM shopline_orders so
        JOIN shopline_customers sc ON LOWER(TRIM(sc.email)) = LOWER(TRIM(so.email))
        WHERE so.payment_status = '已付款' AND so.email IS NOT NULL AND so.email <> '' AND so.product_name ~* #{re}
      ) buyers
      WHERE id NOT IN (SELECT customer_id FROM customer_edit_logs WHERE section = #{conn.quote(MaliciousReturnSync::LOG_SECTION)} AND customer_id IS NOT NULL)
    SQL
  end
end

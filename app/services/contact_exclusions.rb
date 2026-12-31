# frozen_string_literal: true

# 聯絡名單共用排除：黑名單／負向標籤（含同 IG 帳號）、CRM 標記整個客人已流失、
# 買過「肉鹼1代謝錠1薑黃1清纖粉1」組合。回傳 [留下的, { 原因 => [姓名...] }]。
module ContactExclusions
  CARNITINE_COMBO = "肉鹼1代謝錠1薑黃1清纖粉1"
  REASONS = ["黑名單／負向標籤", "已流失", "買過肉鹼組合"].freeze

  # items: 陣列；em_of / name_of：從每個 item 取小寫 email 與姓名
  def self.split(items, em_of:, name_of:)
    ems = items.map(&em_of)
    blocked = MessageListBuilder.blacklisted_emails
    churned = MessageListBuilder.churned_emails(nil).select { |_, label| label.to_s.end_with?("：全部") } # 只排整個客人流失
    combo   = ShoplineOrder.where(payment_status: "已付款").where("product_name ILIKE ?", "%#{CARNITINE_COMBO}%")
                           .where("LOWER(TRIM(email)) IN (?)", ems.presence || [""])
                           .distinct.pluck(Arel.sql("LOWER(TRIM(email))")).to_set
    excluded = REASONS.index_with { [] }
    keep = items.select do |it|
      em = em_of.call(it)
      reason = if blocked.key?(em) then REASONS[0]
               elsif churned.key?(em) then REASONS[1]
               elsif combo.include?(em) then REASONS[2]
               end
      excluded[reason] << (name_of.call(it).presence || em) if reason
      reason.nil?
    end
    [keep, excluded]
  end
end

# frozen_string_literal: true

module OrderBrief
  # 訂單簡報頁上的「匯入後自動檢查」：原本每天跑簡報時要人工另外查、另外回報的幾件事，
  # 匯入訂單後各自的 sync 已經自動做了，這裡只把結果整理成一段文字放在簡報上面（2027-01-01）。
  #   1. 重複匯入：同一天「單號＋品名＋數量」出現兩次以上（同檔上傳兩次時唯一索引擋不住）
  #   2. 新貼「購物金高依賴」負向標籤的人（NegativeTagSync，看貼標那張單的訂單日期）
  #   3. 傳訊名單自動標「已買」（MessageLists::MarkPurchased，purchased_on 在這幾天）
  #   4. 未付款客人（UnpaidOrders，/unpaid_orders）
  # 只讀資料、不寫任何東西。
  class AutoChecks
    MAX_NAMES = 10

    def initialize(days)
      @days = days.is_a?(Range) ? days : (days..days)
    end

    def to_text
      lines = ["✅ #{label} 匯入後自動檢查"]
      lines.concat(duplicate_lines)
      lines.concat(negative_tag_lines)
      lines.concat(purchased_lines)
      lines.concat(unpaid_lines)
      lines.join("\n")
    end

    # 同一天同單號同品名同數量出現兩次以上的行數（多出來的行數）
    def duplicates
      ShoplineOrder.valid_paid.where("order_date::date BETWEEN ? AND ?", @days.first, @days.last)
                   .group(Arel.sql("order_date::date"), :order_number, :product_name, :quantity)
                   .having("COUNT(*) > 1").count
                   .each_with_object(Hash.new(0)) { |((date, *), n), h| h[date.to_date] += n - 1 }
    end

    def negative_tagged
      logs = CustomerEditLog.where(section: NegativeTagSync::LOG_SECTION).where("changes_json->'order'->>1 IS NOT NULL")
                            .where(created_at: (@days.first - 1).beginning_of_day..)
                            .pluck(:customer_name, Arel.sql("changes_json->'order'->>1"), Arel.sql("changes_json->'credit_share'->>1"))
      return [] if logs.empty?

      dates = ShoplineOrder.where(order_number: logs.map { |l| l[1] }).group(:order_number).minimum(Arel.sql("order_date::date"))
      logs.select { |_, num, _| (d = dates[num]) && @days.cover?(d.to_date) }.uniq { |l| l[1] }
    end

    def purchased
      MessageListRecipient.joins(:message_list).where(purchased_on: @days)
                          .pluck("message_lists.id", "message_lists.name", :full_name, :email)
                          .group_by { |id, name, *| [id, name] }
    end

    def unpaid
      cases = UnpaidCase.where(case_date: @days)
      { total: cases.count, by_status: cases.group(:status).count }
    end

    private

    def label = @days.first == @days.last ? md(@days.first) : "#{md(@days.first)}–#{md(@days.last)}"
    def md(date) = "#{date.month}/#{date.day}"

    def duplicate_lines
      dup = duplicates
      return ["・重複匯入：沒有"] if dup.empty?

      ["・⚠️ 重複匯入：#{dup.sort.map { |d, n| "#{md(d)} 多 #{n} 行" }.join('、')}（同一份檔案可能上傳了兩次，數字會偏高，要先清掉）"]
    end

    def negative_tag_lines
      tagged = negative_tagged
      return ["・新貼「購物金高依賴」標籤：沒有"] if tagged.empty?

      names = tagged.first(MAX_NAMES).map { |name, _, share| share ? "#{name}（折抵 #{share}）" : name }
      more = tagged.size > MAX_NAMES ? " 等" : ""
      ["・新貼「購物金高依賴」標籤 #{tagged.size} 人：#{names.join('、')}#{more}（已自動從還沒傳的名單拿掉，CRM 待辦不要列）"]
    end

    def purchased_lines
      groups = purchased
      return ["・傳訊名單標「已買」：沒有"] if groups.empty?

      total = groups.values.sum(&:size)
      ["・傳訊名單標「已買」#{total} 人（還沒傳的名單，傳的時候跳過）："] +
        groups.map do |(id, name), rows|
          people = rows.map { |*, full, email| full.presence || email }
          "  - #{name}（##{id}）：#{people.first(MAX_NAMES).join('、')}#{people.size > MAX_NAMES ? ' 等' : ''}"
        end
    end

    def unpaid_lines
      u = unpaid
      return ["・未付款：沒有"] if u[:total].zero?

      s = u[:by_status]
      self_paid = s.fetch("self_paid", 0)
      pending = s.fetch("pending", 0)
      parts = ["#{u[:total]} 人沒付成"]
      parts << "#{self_paid} 人已自己付掉" if self_paid.positive?
      parts << "#{pending} 人待客服聯絡" if pending.positive?
      ["・未付款：#{parts.join('，')}（/unpaid_orders）"]
    end
  end
end

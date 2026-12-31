# frozen_string_literal: true

require "test_helper"

module OrderBrief
  class AutoChecksTest < ActiveSupport::TestCase
    DAY = Date.new(2026, 12, 30)

    def paid(number, email, product: "全能6", at: Time.utc(2026, 12, 30, 12))
      ShoplineOrder.create!(order_number: number, email: email, product_name: product, quantity: 1, total_amount: 6000,
                            checkout_amount: 6000, payment_status: "已付款", order_date: at)
    end

    test "全部沒事時每項都寫「沒有」" do
      paid("#A1", "a@example.com")
      text = AutoChecks.new(DAY).to_text
      assert_includes text, "12/30 匯入後自動檢查"
      assert_includes text, "重複匯入：沒有"
      assert_includes text, "新貼「購物金高依賴」標籤：沒有"
      assert_includes text, "傳訊名單標「已買」：沒有"
      assert_includes text, "未付款：沒有"
    end

    test "抓到重複匯入、新貼負向標籤、名單已買、未付款" do
      paid("#A1", "a@example.com")
      ShoplineOrder.create!(order_number: "#A1", email: "a@example.com", product_name: "全能6", quantity: 1, total_amount: 6000,
                            checkout_amount: 6000, payment_status: "已付款", order_date: Time.utc(2026, 12, 30, 12),
                            source_row_hash: "dup-row")
      paid("#B1", "b@example.com")
      paid("#OLD", "c@example.com", at: Time.utc(2026, 11, 1, 12))

      CustomerEditLog.create!(customer_name: "Bella", section: NegativeTagSync::LOG_SECTION,
                              changes_json: { "order" => [nil, "#B1"], "credit_share" => [nil, "62%"] })
      CustomerEditLog.create!(customer_name: "舊單的人", section: NegativeTagSync::LOG_SECTION,
                              changes_json: { "order" => [nil, "#OLD"] })

      list = MessageList.create!(name: "全能回購", sent_on: DAY + 2, target_product: "全能")
      list.recipients.create!(email: "a@example.com", full_name: "Amy", purchased_on: DAY)
      list.recipients.create!(email: "z@example.com", full_name: "沒買的人")

      UnpaidCase.create!(email: "u1@example.com", case_date: DAY, status: "pending")
      UnpaidCase.create!(email: "u2@example.com", case_date: DAY, status: "self_paid")

      text = AutoChecks.new(DAY).to_text
      assert_includes text, "⚠️ 重複匯入：12/30 多 1 行"
      assert_includes text, "新貼「購物金高依賴」標籤 1 人：Bella（折抵 62%）"
      assert_not_includes text, "舊單的人"
      assert_includes text, "傳訊名單標「已買」1 人"
      assert_includes text, "全能回購（##{list.id}）：Amy"
      assert_not_includes text, "沒買的人"
      assert_includes text, "未付款：2 人沒付成，1 人已自己付掉，1 人待客服聯絡"
    end
  end
end

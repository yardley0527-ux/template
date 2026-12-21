# frozen_string_literal: true

require "test_helper"

module SalesDaily
  class LineDigestTest < ActiveSupport::TestCase
    class FakeLine
      attr_reader :sent

      def initialize = @sent = []
      def push_texts(to, texts) = @sent << [to, texts]
    end

    DAY = Date.new(2026, 10, 3)

    setup do
      @old_token = ENV["LINE_REPORT_CHANNEL_ACCESS_TOKEN"]
      ENV["LINE_REPORT_CHANNEL_ACCESS_TOKEN"] = "token"
      LineBotGroup.create!(group_id: "Csales", name: "苼莛國際-銷售後台", subscriptions: ["sales_daily"])
      LineBotGroup.create!(group_id: "Cbrief", subscriptions: ["order_brief"])

      ShoplineCustomer.create!(email: "gold@example.com", full_name: "金卡客", membership_level: "金卡", birthdate: Date.new(1990, 5, 1))
      ShoplineCustomer.create!(email: "new@example.com", full_name: "新客", membership_level: "一般會員", birthdate: Date.new(1980, 5, 1))

      order("#G0", "gold@example.com", Date.new(2026, 9, 1), "全能3", 3, total: 9000, checkout: 9000)
      order("#G1", "gold@example.com", Date.new(2026, 10, 1), "全能12送1", 1, total: 160_000, checkout: 160_000)
      order("#G2", "gold@example.com", DAY, "PDRN1", 2, total: 6000, checkout: 5000)
      order("#G2", "gold@example.com", DAY, "全能2", 1, total: 6000, checkout: 1000)  # 同一張單第二行
      order("#N1", "new@example.com", DAY, "PDRN1", 1, total: nil, checkout: 2750)     # 整單金額空白→用 checkout
    end

    teardown { ENV["LINE_REPORT_CHANNEL_ACCESS_TOKEN"] = @old_token }

    def order(number, email, date, product, quantity, total:, checkout:)
      ShoplineOrder.create!(order_number: number, email: email, product_name: product, quantity: quantity, total_amount: total,
                            checkout_amount: checkout, payment_status: "已付款", order_date: Time.utc(date.year, date.month, date.day, 12))
    end

    test "前一天訂單、當月累計、卡別、年齡層、熱銷商品" do
      text = LineDigest.new(DAY, line: FakeLine.new).message

      assert_includes text, "📊 10/3（六） SL 訂單\n訂單 2 單｜營收 $8,750（均 $4,375）\n舊客 1人/1單 $6,000（均 $6,000）\n新客 1人/1單 $2,750（均 $2,750）"
      assert_includes text, "📅 10 月累計（10/1–10/3）\n$168,750｜3 天中 1 天達標\n日均 $56,250（日目標 $150,000）\n舊客 $166,000｜新客 $2,750"
      assert_includes text, "金卡 1人/1單 $6,000（均 $6,000）\n銀卡 0 人"
      assert_includes text, "新客 1人/1單 $2,750（均 $2,750）"
      assert_includes text, "30-39 1人/1單 $6,000（均 $6,000）\n40-49 1人/1單 $2,750（均 $2,750）"
      assert_includes text, "1. PDRN1\n  3 個／2 單｜$7,750（88.6%）\n2. 全能2\n  1 個／1 單｜$1,000（11.4%）"
    end

    test "重點摘要：營收和上週同一天比、新舊客佔比、卡別、年齡層、營收最高商品、月累計" do
      order("#L1", "gold@example.com", DAY - 7, "全能2", 1, total: 5000, checkout: 5000)
      text = LineDigest.new(DAY, line: FakeLine.new).summary

      assert text.start_with?("📝 10/3 重點摘要\n")
      assert_includes text, "・營收 $8,750，差 $141,250 沒達標（日目標 $150,000）；比上週同一天（9/26）$5,000，多 75%"
      assert_includes text, "・新客 1 人 $2,750，佔 31%（上週同一天 0%）；客單價新客 $2,750、舊客 $6,000"
      assert_includes text, "・舊客裡金卡營收最多，$6,000，佔總營收 69%"
      assert_includes text, "・30-39 歲營收最多，佔 69%，其次 40-49 歲 31%"
      assert_includes text, "・營收最高的商品：PDRN1 $7,750（89%）、全能2 $1,000（11%）"
      assert_includes text, "・10 月累計 $168,750，日均 $56,250，是日目標的 0.4 倍；照這個速度整月約 $1,743,750"
    end

    test "下一步行動：營收掉＋很久沒傳名單、沒有黑金卡、新客、月目標落後；LINE 不發" do
      order("#L1", "gold@example.com", DAY - 7, "全能12送1", 1, total: 100_000, checkout: 100_000)
      MessageList.create!(name: "9/28 全能回購名單", sent_on: Date.new(2026, 9, 28), target_product: "全能", source: "manual")
      text = LineDigest.new(DAY..DAY, line: FakeLine.new).actions

      assert text.start_with?("👉 10/3 下一步行動\n1. 營收比上週同一天少 91%，最後一份人工名單是 9/28 傳的，已經 5 天沒傳 → 排下一份回購名單")
      assert_includes text, "\n2. 1 位新客 → 照「CRM 今日待辦」3 天內歡迎"
      assert_includes text, "\n3. 10 月目標 $4,650,000 還差 $4,481,250，剩 28 天每天要 $160,045（目前日均 $56,250）"
      assert_not_includes text, "沒有黑卡、金卡下單" # 金卡客有買
      assert_not_includes LineDigest.new(DAY, line: FakeLine.new).message, "下一步行動"
    end

    test "下一步行動：某天沒有黑金卡下單，列出黑金卡多久沒買的人數" do
      ShoplineCustomer.create!(email: "black@example.com", full_name: "黑卡客", membership_level: "黑卡")
      order("#B0", "black@example.com", Date.new(2026, 6, 1), "全能3", 1, total: 9000, checkout: 9000)
      order("#N3", "new@example.com", Date.new(2026, 10, 4), "PDRN1", 1, total: 2750, checkout: 2750)
      text = LineDigest.new(DAY..Date.new(2026, 10, 4), line: FakeLine.new).actions

      assert_includes text, "10/4 沒有黑卡、金卡下單 → 黑金卡有 1 人超過 60 天沒買"
    end

    test "重點摘要：多天時列最高最低的一天、沒有黑金卡的日子；上週沒訂單就不比" do
      order("#N2", "new@example.com", Date.new(2026, 10, 4), "PDRN1", 1, total: 2750, checkout: 2750)
      text = LineDigest.new(DAY..Date.new(2026, 10, 4), line: FakeLine.new).summary

      assert_includes text, "・2 天營收 $11,500，0 天達標，日均 $5,750（日目標 $150,000）\n"
      assert_includes text, "・最高 10/3（六） $8,750，最低 10/4（日） $2,750"
      assert_includes text, "10/4 沒有黑卡、金卡下單"
      assert_not_includes text, "上週同期"
      assert_not_includes LineDigest.new(DAY, line: FakeLine.new).message, "重點摘要" # LINE 不發
    end

    test "好幾天不加總：每一段都每天各一塊，網頁另有每天的直條圖資料" do
      order("#G3", "gold@example.com", Date.new(2026, 10, 4), "PDRN1", 1, total: 2750, checkout: 2750)
      digest = LineDigest.new(DAY..Date.new(2026, 10, 4), line: FakeLine.new)
      text = digest.message

      assert_includes text, "📊 10/3（六）–10/4（日） SL 訂單\n\n10/3（六） ❌\n訂單 2 單｜營收 $8,750（均 $4,375）\n舊客 1人/1單 $6,000（均 $6,000）\n新客 1人/1單 $2,750（均 $2,750）\n\n10/4（日） ❌\n訂單 1 單｜營收 $2,750（均 $2,750）\n舊客 1人/1單 $2,750"
      assert_not_includes text, "訂單 3 單" # 不加總
      assert_includes text, "📅 10 月累計（10/1–10/4）\n$171,500｜4 天中 1 天達標"
      assert_includes text, "👑 10/3–10/4 購買卡別\n\n10/3（六）\n黑卡 0 人\n金卡 1人/1單 $6,000"
      assert_includes text, "10/4（日）\n黑卡 0 人\n金卡 1人/1單 $2,750"
      assert_includes text, "🎂 10/3–10/4 年齡層\n\n10/3（六）\n30-39 1人/1單 $6,000（均 $6,000）\n40-49 1人/1單 $2,750（均 $2,750）\n\n10/4（日）\n30-39 1人/1單 $2,750"
      assert_includes text, "🔥 10/3–10/4 熱銷商品\n\n10/3（六）\n1. PDRN1\n  3 個／2 單｜$7,750（88.6%）\n2. 全能2"
      assert_includes text, "10/4（日）\n1. PDRN1\n  1 個／1 單｜$2,750（100.0%）"

      charts = digest.charts
      assert_equal [0, 2, 3, 4], charts.keys
      assert_equal ["10/3（六）", "10/4（日）"], charts[0][:labels]
      assert_equal [{ name: "舊客", data: [6000, 2750] }, { name: "新客", data: [2750, 0] }], charts[0][:series]
      assert_equal [6000, 2750], charts[2][:series].find { |x| x[:name] == "金卡" }[:data]
      assert_equal [["30-39", 2], ["40-49", 3]], charts[3][:series].map { |x| x.values_at(:name, :slot) } # 顏色跟著年齡層走
      assert_equal 6, charts[2][:series].last[:slot] # 新客固定第 7 色
      assert_equal [{ name: "PDRN1", data: [3, 1] }, { name: "全能2", data: [1, 0] }], charts[4][:series]
      assert_empty LineDigest.new(DAY, line: FakeLine.new).charts # 一天不畫圖
    end

    test "上次發到 10/1、10/2 漏發也不補，只報昨天（after_import 的算法）" do
      LineDigestDelivery.create!(topic: "sales_daily", report_date: Date.new(2026, 10, 1))
      line = FakeLine.new
      assert_equal 1, LineDigest.new(LineDigestDelivery.pending_days("sales_daily", through: DAY), line: line).call
      assert line.sent.first.last.first.start_with?("📊 10/3（六） SL 訂單")
      assert LineDigestDelivery.exists?(topic: "sales_daily", report_date: DAY)
      assert_not LineDigestDelivery.exists?(topic: "sales_daily", report_date: Date.new(2026, 10, 2))
    end

    test "只發給有訂閱的群組，同一天只發一次；當天沒訂單不發" do
      line = FakeLine.new
      assert_equal 1, LineDigest.new(DAY, line: line).call
      assert_equal ["Csales"], line.sent.map(&:first)
      assert_equal 0, LineDigest.new(DAY, line: line).call
      assert_equal 0, LineDigest.new(Date.new(2026, 10, 2), line: line).call
      assert_equal 1, line.sent.size
    end
  end
end

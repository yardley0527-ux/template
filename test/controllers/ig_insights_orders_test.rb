require "test_helper"

# 限動下單結果：GA4 來源對回訂單、同期商品銷售、專屬連結、會員頁反查
class IgInsightsOrdersTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  class FakeGa
    def initialize(rows) = @rows = rows
    def post_json(_url, _body) = { "rows" => @rows.map { |d, rev| { "dimensionValues" => d.map { |v| { "value" => v } }, "metricValues" => [{ "value" => rev.to_s }] } } }
  end

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "ig_orders@test.com", username: "ig_orders", password: "password123", role: role)
    @acc = MuseAccount.find_or_create_by!(product_name: "薑黃")
    # 12/21 21:57 起 7 張，第 7 張是價格卡（有連結、點擊 8）
    7.times do |i|
      id = "s#{i + 1}"
      at = Time.zone.parse("2026-12-21 21:57 +0800") + (i * 3).minutes
      IgInsightSnapshot.create!(account_key: "shengting.slim", kind: "story", external_id: id, day: Date.new(2026, 12, 21), posted_at: at,
                                media_type: "IMAGE", metrics: { "reach" => 177 - i * 9, "views" => 200 }, fetched_at: at + 14.hours)
      MuseRecord.create!(muse_account: @acc, record_type: "IG限動", external_id: "story-#{id}", title: "t", received_at: Time.current,
                         payload: { "account" => "shengting.slim", "ig_media_id" => id, "topic" => (i == 6 ? "全部組合價格圖卡" : "客人心得#{i + 1}"),
                                    "topic_category" => (i == 6 ? "優惠" : "客人心得"), "posted_at" => at.iso8601,
                                    "link_url" => (i == 6 ? "https://www.yardley.tw/products/turmeric" : nil), "text" => (i == 6 ? "連結貼紙：全年最低下殺" : nil) }.compact)
    end
    MuseRecord.create!(muse_account: @acc, record_type: "IG貼文數據", external_id: "m7", received_at: Time.current,
                       payload: { "post_id" => "story-s7", "reach" => 113, "link_clicks" => 8, "measured_at" => "2026-12-22T08:00:00+08:00" })
    @cust = ShoplineCustomer.create!(email: "buyer@test.com")
  end

  def order(number, product, amount, status: "已付款", email: "buyer@test.com", customer: @cust, name: "王小明")
    ShoplineOrder.create!(order_number: number, product_name: product, quantity: 1, total_amount: amount, checkout_amount: amount,
                          payment_status: status, email: email, customer_name: name, shopline_customer_id: customer&.id,
                          order_date: OrderResultsDate.call(number))
  end

  module OrderResultsDate
    def self.call(number) = IgInsights::OrderResults.placed_at(number).to_date
  end

  def sync(rows)
    IgInsights::OrderSourceSync.new(start_date: Date.new(2026, 12, 21), end_date: Date.new(2026, 12, 22), client: FakeGa.new(rows),
                                    now: Time.zone.parse("2026-12-22 23:30 +0800")).call
  end

  test "GA4 來源分層：專屬連結追到第幾張、只帶帳號、IG 沒專屬連結、其他來源、GA4 還沒處理" do
    sync([
      [%w[20261221143000111 instagram ig_story igs_slim_20261221 card7], 8960],
      [%w[20261221143000222 instagram ig_story igs_slim_20261221 set], 3000],
      [%w[20261221143000333 instagram ig_story igs_slim (not\ set)], 3000],
      [%w[20261221143000444 instagram.com referral (referral) (not\ set)], 3000],
      [%w[20261221143000555 omnichat broadcast_line x (not\ set)], 3000],
      [["20261221143000666", "(not set)", "(not set)", "(not set)", ""], 3000]
    ])
    got = IgOrderSource.order(:order_number).pluck(:level, :account_key, :day, :card_index)
    assert_equal ["card", "shengting.slim", Date.new(2026, 12, 21), 7], got[0]
    assert_equal ["set", "shengting.slim", Date.new(2026, 12, 21), nil], got[1]
    assert_equal ["account", "shengting.slim", nil, nil], got[2]
    assert_equal %w[ig other unknown], got[3..].map(&:first)
    assert_equal "success", SyncRun.where(source: "ig_order_sources").last.status
  end

  test "總覽：同一列看得到第 7 張點擊 8 次、可歸因下單／付款筆數金額；點開看下單會員、付款狀態、來源；同期同商品標來源未確認" do
    IgStoryLink.create!(account_key: "shengting.slim", day: Date.new(2026, 12, 21), card_index: 7, target_url: "https://www.yardley.tw/products/turmeric")
    order("#20261221143000111", "薑黃6", 8960)                                   # 22:30 從第 7 張下單、已付款
    order("#20261221150000222", "薑黃3", 4480, status: "未付款", name: "林小華")    # 23:00 從第 7 張下單、未付款
    order("#20261221160000333", "薑黃2", 3384, name: "陳大同")                     # 00:00 買薑黃、來源是 LINE
    order("#20261222140000444", "薑黃1", 1690, name: "太晚")                       # 22:00（超過 24 小時）
    sync([[%w[20261221143000111 instagram ig_story igs_slim_20261221 card7], 8960],
          [%w[20261221150000222 instagram ig_story igs_slim_20261221 card7], 4480],
          [%w[20261221160000333 omnichat broadcast_line x (not\ set)], 3384]])
    SyncRun.where(source: "ig_order_sources").update_all(started_at: Time.zone.parse("2026-12-23 12:00 +0800"))

    travel_to Time.zone.parse("2026-12-23 12:30 +0800") do
      get ig_insights_path(day: "2026-12-21")
      body = response.body
      assert_includes body, "<div>下單結果</div>"
      assert_includes body, "點擊 <span class=\"igb-num\">8</span> 次"
      assert_match(/下單 <span class="igb-num">2<\/span> 筆・已付款 <span class="igb-num">1<\/span> 筆/, body)
      assert_includes body, "NT$8,960"
      assert_includes body, "發文後 24 小時商品銷售：1 筆・已付款 NT$3,384・來源未確認"
      assert_includes body, "沿用第 7 張的寫法（有已付款訂單）"
      assert_includes body, "已付款筆數、金額，跟這次的 1 筆／NT$8,960 比"

      get ig_insights_path(day: "2026-12-21", orders: "shengting.slim")
      body = response.body
      assert_includes body, "可歸因訂單（來源對到這組限動）：2 筆"
      assert_includes body, "王小明"
      assert_includes body, "林小華"
      assert_includes body, "未付款"
      assert_includes body, "IG 限動・薑黃・12/21・第 7 張 ↗"
      assert_includes body, "陳大同"
      assert_includes body, "其他來源：omnichat / broadcast_line"
      assert_not_includes body, "太晚"
      assert_includes body, "追到這張的訂單 <b>2</b> 筆・已付款 <b>1</b> 筆"
    end
  end

  test "沒用專屬連結：寫追不到、同期同商品照實列、今晚建議加專屬連結；觀察期內寫統計中和資料截至時間" do
    order("#20261221160000333", "薑黃2", 3384)
    order("#20261222150000999", "全能1", 100) # 讓訂單資料截至 12/22 23:00
    travel_to Time.zone.parse("2026-12-23 12:30 +0800") do
      get ig_insights_path(day: "2026-12-21")
      assert_includes response.body, "沒用專屬連結"
      assert_includes response.body, "發文後 24 小時商品銷售：1 筆・已付款 NT$3,384・來源未確認"
      assert_includes response.body, "今晚連結貼紙改用專屬連結"
    end
    travel_to Time.zone.parse("2026-12-22 12:00 +0800") do
      get ig_insights_path(day: "2026-12-21")
      assert_includes response.body, "統計中"
      assert_includes response.body, "觀察期到 12/22 21:57"
    end
  end

  test "有專屬連結、有點擊、觀察期結束且資料齊了仍 0 筆：寫 0 筆可歸因，建議檢查商品頁／優惠／結帳" do
    IgStoryLink.create!(account_key: "shengting.slim", day: Date.new(2026, 12, 21), card_index: 7, target_url: "https://www.yardley.tw/products/turmeric")
    order("#20261222150000999", "全能1", 100)
    sync([])
    SyncRun.where(source: "ig_order_sources").update_all(started_at: Time.zone.parse("2026-12-23 12:00 +0800"))
    travel_to Time.zone.parse("2026-12-23 12:30 +0800") do
      get ig_insights_path(day: "2026-12-21")
      assert_includes response.body, "<span class=\"igb-num\">0</span> 筆可歸因訂單"
      assert_includes response.body, "有點擊但 0 筆可歸因訂單：先檢查商品頁、優惠、結帳"
    end
  end

  test "產生專屬連結：每張一條、帶 UTM、只能是官網網址" do
    post links_ig_insights_path, params: { account_key: "shengting.slim", link_day: "2026-12-22", cards: "5, 7", target_url: "https://www.yardley.tw/products/turmeric?ref=x" }
    assert_redirected_to %r{ig_insights}
    links = IgStoryLink.order(:card_index).to_a
    assert_equal [5, 7], links.map(&:card_index)
    assert_equal "https://www.yardley.tw/products/turmeric?ref=x&utm_source=instagram&utm_medium=ig_story&utm_campaign=igs_slim_20261222&utm_content=card7", links.last.url
    post links_ig_insights_path, params: { account_key: "shengting.slim", link_day: "2026-12-22", cards: "", target_url: "https://evil.example.com/x" }
    assert_equal 2, IgStoryLink.count
    travel_to Time.zone.parse("2026-12-22 20:00 +0800") do
      get ig_insights_path(day: "2026-12-21")
      assert_includes response.body, "utm_content=card5"
    end
  end

  test "會員頁：訂單列出來源，點得回那組限動的那一張；從 IG 頁帶訂單號進來會跳到那筆" do
    order("#20261221143000111", "薑黃6", 8960)
    12.times { |i| order("#2026120110000#{i.to_s.rjust(4, '0')}", "全能1", 100) }
    sync([[%w[20261221143000111 instagram ig_story igs_slim_20261221 card7], 8960]])
    get customer_path(@cust, order: "20261221143000111")
    body = response.body
    assert_includes body, "<th>來源</th>"
    assert_includes body, "IG 限動・薑黃・12/21・第 7 張 ↗"
    assert_includes body, "card-shengting-slim-7"
    assert_includes body, 'id="order-20261221143000111" style="background:#fff4e5;"'
  end
end

# frozen_string_literal: true

require "test_helper"

class MusePrGiftsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  class FakeLine
    attr_reader :sent
    def initialize = @sent = []
    def push_text(to, text) = @sent << [to, text]
  end

  setup do
    @account = MuseAccount.create!(product_name: "公司 Chloe IG", muse_name: "aespa", can_record_pr_gifts: true)
    @auth = { "Authorization" => "Bearer #{@account.webhook_token}", "CONTENT_TYPE" => "application/json" }
    @customer = ShoplineCustomer.create!(full_name: "王小美", instagram_account: "@Wendy_C_24", membership_level: "黑卡",
                                         phone: "0912345678", email: "w@x.com")
    ShoplineOrder.create!(shopline_customer: @customer, order_number: "SO100", order_date: 2.days.ago, total_amount: 73_000)
    @group = LineBotGroup.create!(group_id: "Cwuliu", name: "物流部", subscriptions: ["pr_gift_shipping"], active: true)
    @fake = FakeLine.new
    LineBot::Client.singleton_class.alias_method :__orig_configured?, :configured?
    LineBot::Client.define_singleton_method(:configured?) { true }
    fake = @fake
    LineBot::Client.singleton_class.alias_method :__orig_new, :new
    LineBot::Client.define_singleton_method(:new) { |*| fake }
  end

  teardown do
    LineBot::Client.singleton_class.alias_method :configured?, :__orig_configured?
    LineBot::Client.singleton_class.alias_method :new, :__orig_new
  end

  def post_gift(body = nil, headers: @auth, **fields)
    body ||= fields
    post "/muse/pr_gifts", params: body.to_json, headers: headers
  end

  test "已決定：直接記成正式紀錄，LINE 通知物流，不帶電話" do
    post_gift(id: "a1", ig_account: "wendy_c_24", decided: true, order_number: "SO100",
              items: [{ product_name: "薑黃", quantity: 1 }], reason: "以前買過薑黃，半年沒回購")
    assert_response :created
    gift = @customer.pr_gifts.sole
    assert_equal "confirmed", gift.status
    assert_equal "muse", gift.source
    assert_equal "Muse aespa", gift.created_by
    assert gift.line_notified_at
    assert_equal 1, response.parsed_body["line_groups_notified"]
    to, text = @fake.sent.sole
    assert_equal "Cwuliu", to
    assert_includes text, "王小美"
    assert_includes text, "IG @wendy_c_24｜黑卡"
    assert_includes text, "#SO100"
    assert_includes text, "薑黃 ×1瓶"
    assert_includes text, "以前買過薑黃"
    assert_includes text, "Muse aespa"
    refute_includes text, "0912345678"
  end

  test "同一個 id 重送不會重複記、不會重複發 LINE" do
    2.times { post_gift(id: "dup", ig_account: "wendy_c_24", decided: true, product_name: "魚油") }
    assert_equal 1, @customer.pr_gifts.count
    assert_equal 1, @fake.sent.size
    assert response.parsed_body["duplicate"]
  end

  test "建議：放待確認，不發 LINE、不算進公關品篩選；老闆確認後才發" do
    post_gift(ig_account: "wendy_c_24", product_name: "膠原蛋白")
    assert_response :created
    gift = @customer.pr_gifts.sole
    assert gift.pending?
    assert_equal "盒", gift.unit
    assert_empty @fake.sent
    assert_empty PrGift.confirmed

    admin = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "o@t.com", username: "boss", password: "password123", role: admin)
    get pending_pr_gifts_path
    assert_response :ok
    assert_includes response.body, "膠原蛋白"

    patch confirm_customer_pr_gift_path(@customer, gift, back: "pending")
    assert_redirected_to pending_pr_gifts_path
    gift.reload
    refute gift.pending?
    assert_equal "boss", gift.confirmed_by
    assert_equal 1, @fake.sent.size
    assert_includes @fake.sent.first.last, "最近一張是 #SO100"
  end

  test "沒勾可記公關品回 403；找不到 IG 回 404；金鑰錯回 401" do
    post_gift({ ig_account: "nobody_here", product_name: "魚油" })
    assert_response :not_found

    @account.update!(can_record_pr_gifts: false)
    post_gift({ ig_account: "wendy_c_24", product_name: "魚油" })
    assert_response :forbidden

    post_gift({ ig_account: "wendy_c_24", product_name: "魚油" }, headers: { "Authorization" => "Bearer #{'x' * 40}", "CONTENT_TYPE" => "application/json" })
    assert_response :unauthorized
    assert_equal 0, PrGift.count
  end

  test "給訂單編號就用訂單的客人" do
    post_gift(order_number: "SO100", decided: true, product_name: "全能")
    assert_response :created
    assert_equal @customer, PrGift.sole.shopline_customer
  end
end

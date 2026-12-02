# frozen_string_literal: true

require "test_helper"

class MessageListsMarkPurchasedTest < ActiveSupport::TestCase
  setup do
    @day = Date.new(2026, 11, 24)
    @upcoming = MessageList.create!(name: "未傳代謝錠", sent_on: @day + 1, target_product: "代謝錠", source: "manual")
    @sent = MessageList.create!(name: "已傳代謝錠", sent_on: @day, target_product: "代謝錠", source: "manual")
    @omni = MessageList.create!(name: "未傳全能", sent_on: @day + 1, target_product: "全能", source: "manual")
    [@upcoming, @sent, @omni].each do |l|
      l.recipients.create!(email: "buyer@example.com", full_name: "買家")
      l.recipients.create!(email: "other@example.com", full_name: "沒買")
    end
    order(email: " Buyer@Example.com ", product: "代謝錠2送1", status: "已付款", date: @day)
    order(email: "other@example.com", product: "代謝錠2送1", status: "未付款", date: @day)
  end

  test "marks buyers of the target product on lists not yet sent" do
    results = MessageLists::MarkPurchased.call(@day)

    assert_equal [@upcoming.id], results.map { |r| r[:list].id }
    assert_equal @day, @upcoming.recipients.find_by(email: "buyer@example.com").purchased_on
    assert_nil @upcoming.recipients.find_by(email: "other@example.com").purchased_on
    assert_nil @sent.recipients.find_by(email: "buyer@example.com").purchased_on
    assert_nil @omni.recipients.find_by(email: "buyer@example.com").purchased_on
  end

  test "keeps the earliest purchase date" do
    @upcoming.recipients.find_by(email: "buyer@example.com").update!(purchased_on: @day - 1)

    assert_empty MessageLists::MarkPurchased.call(@day)
    assert_equal @day - 1, @upcoming.recipients.find_by(email: "buyer@example.com").purchased_on
  end

  test "recent：匯入後跑近 7 天，由舊到新、留最早那天，再跑一次不會重複" do
    order(email: "buyer@example.com", product: "代謝錠1", status: "已付款", date: @day - 2)
    later = MessageList.create!(name: "更晚傳代謝錠", sent_on: @day + 3, target_product: "代謝錠", source: "manual")
    later.recipients.create!(email: "buyer@example.com", full_name: "買家")

    results = MessageLists::MarkPurchased.recent(today: @day + 1)

    assert_equal @day - 2, later.recipients.find_by(email: "buyer@example.com").purchased_on
    assert_equal @day - 2, @upcoming.recipients.find_by(email: "buyer@example.com").purchased_on
    assert_equal [@day - 2], results.map { |r| r[:date] }.uniq
    assert_empty MessageLists::MarkPurchased.recent(today: @day + 1)
  end

  private

  def order(email:, product:, status:, date:)
    ShoplineOrder.create!(email: email, product_name: product, payment_status: status, order_date: Time.utc(date.year, date.month, date.day), # 匯入的 order_date 存 UTC 午夜
                          order_number: "##{SecureRandom.hex(4)}", customer_name: "x")
  end
end

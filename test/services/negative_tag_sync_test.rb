# frozen_string_literal: true

require "test_helper"

class NegativeTagSyncTest < ActiveSupport::TestCase
  TAG = NegativeTagSync::TAG

  def customer(email, ig: nil)
    ShoplineCustomer.create!(shopline_id: SecureRandom.hex(12), email: email, full_name: email.split("@").first, instagram_account: ig)
  end

  def order(email, days_ago, paid:, gross:, name: "全能1", ig: nil, number: "##{SecureRandom.hex(8)}")
    ShoplineOrder.create!(order_number: number, email: email, product_name: name, quantity: 1, checkout_amount: gross,
                          total_amount: paid, payment_status: "已付款", order_date: Date.current - days_ago,
                          customer_name: email, instagram_account: ig)
  end

  def tags(customer) = customer.reload.customer_profile&.negative_tags.to_a

  test "tags customers away 180+ days, or back after 180+ days, whose last order was at least half credit" do
    away, back, active, cash, old_credit = %w[away back active cash oldcredit].map { |n| customer("#{n}@example.com") }
    order(away.email, 200, paid: 100, gross: 2000)
    order(back.email, 356, paid: 2000, gross: 2000)
    order(back.email, 1, paid: 63, gross: 4160)
    order(active.email, 30, paid: 2000, gross: 2000)
    order(active.email, 1, paid: 63, gross: 4160)
    order(cash.email, 300, paid: 1500, gross: 2000)
    order(old_credit.email, 400, paid: 63, gross: 2000)
    order(old_credit.email, 10, paid: 2000, gross: 2000)

    assert_equal %w[away back], NegativeTagSync.call[:added].sort
    assert_equal [TAG], tags(away)
    assert_equal [TAG], tags(back)
    [active, cash, old_credit].each { |c| assert_empty tags(c) }
  end

  test "duplicate bundle rows are not mistaken for credit" do
    a, b = customer("gift@example.com"), customer("swap@example.com")
    order(a.email, 300, paid: 16_920, gross: 16_920, name: "全能12", number: "#DUP1")
    order(a.email, 300, paid: nil, gross: 16_920, name: "全能12送1", number: "#DUP1")
    order(b.email, 300, paid: 10_700, gross: 10_700, name: "代謝錠3薑黃4", number: "#DUP2")
    order(b.email, 300, paid: nil, gross: 10_700, name: "薑黃4代謝錠3", number: "#DUP2")

    assert_empty NegativeTagSync.call[:added]
  end

  test "a recent purchase from another account with the same IG counts" do
    main = customer("main@example.com", ig: "same_person")
    order(main.email, 300, paid: 63, gross: 2000, ig: "same_person")
    order("alt@example.com", 5, paid: 2000, gross: 2000, ig: "Same_Person")

    assert_empty NegativeTagSync.call[:added]
  end

  test "does not put back a tag someone removed until a new qualifying order" do
    c = customer("removed@example.com")
    order(c.email, 400, paid: 63, gross: 2000)
    NegativeTagSync.call
    c.reload.customer_profile.update!(negative_tags: [])

    assert_empty NegativeTagSync.call[:added]
    assert_empty tags(c)

    order(c.email, 1, paid: 63, gross: 2000)
    assert_equal ["removed"], NegativeTagSync.call[:added]
  end

  test "removes newly tagged customers from lists not yet sent and keeps past ones; dry run writes nothing" do
    c = customer("listed@example.com")
    order(c.email, 300, paid: 63, gross: 2000)
    upcoming, past = [Date.current + 1, Date.current - 5].map do |day|
      MessageListBuilder.create!(name: "名單", sent_on: day, target_product: "全能", emails: [c.email])
    end

    assert_equal 1, NegativeTagSync.call(dry_run: true)[:matched].size
    assert_empty tags(c)

    NegativeTagSync.call
    assert_equal 0, upcoming.recipients.count
    assert_equal 1, past.recipients.count
  end
end

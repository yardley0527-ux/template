# frozen_string_literal: true

require "test_helper"

class MessageListBuilderTest < ActiveSupport::TestCase
  def make_customer(email:, ig: nil, name: nil, blacklisted: false, brand_blacklisted: false)
    c = ShoplineCustomer.create!(shopline_id: SecureRandom.hex(12), email: email, instagram_account: ig, full_name: name)
    if blacklisted || brand_blacklisted
      CustomerProfile.create!(shopline_customer_id: c.id, blacklisted: blacklisted, brand_ambassador_blacklisted: brand_blacklisted)
    end
    c
  end

  def build(emails, note: "原始口徑")
    MessageListBuilder.create!(name: "測試名單", sent_on: Date.current, target_product: "全能", emails: emails, source_note: note)
  end

  test "excludes brand-ambassador and general blacklisted customers and records them in source_note" do
    make_customer(email: "ok@example.com")
    make_customer(email: "brand@example.com", name: "大使黑", brand_blacklisted: true)
    make_customer(email: "black@example.com", name: "一般黑", blacklisted: true)

    list = build(%w[ok@example.com Brand@Example.com black@example.com])

    assert_equal ["ok@example.com"], list.recipients.pluck(:email)
    assert_includes list.source_note, "原始口徑"
    assert_includes list.source_note, "已排除黑名單／負向標籤 2 人"
    assert_includes list.source_note, "大使黑"
  end

  test "excludes other accounts of a blacklisted customer sharing the same IG" do
    make_customer(email: "main@example.com", ig: "SameIG", name: "多帳號", brand_blacklisted: true)
    make_customer(email: "alt@example.com", ig: "sameig", name: "多帳號")
    make_customer(email: "ok@example.com")

    list = build(%w[alt@example.com ok@example.com])

    assert_equal ["ok@example.com"], list.recipients.pluck(:email)
  end

  test "placeholder IG like 無 does not spread the blacklist to unrelated customers" do
    make_customer(email: "black@example.com", ig: "無", blacklisted: true)
    make_customer(email: "other@example.com", ig: "無")

    list = build(%w[other@example.com])

    assert_equal ["other@example.com"], list.recipients.pluck(:email)
    assert_equal "原始口徑", list.source_note
  end

  test "excludes customers with a negative tag, but the blacklist-only condition leaves them in" do
    tagged = make_customer(email: "credit@example.com", ig: "credit_ig", name: "購物金客")
    CustomerProfile.create!(shopline_customer_id: tagged.id, negative_tags: ["購物金高依賴"])
    make_customer(email: "credit2@example.com", ig: "credit_ig")
    make_customer(email: "ok@example.com")

    list = build(%w[credit@example.com credit2@example.com ok@example.com])

    assert_equal ["ok@example.com"], list.recipients.pluck(:email)
    assert_includes list.source_note, "購物金客"
    assert_includes MessageListBuilder.blacklisted_igs, "credit_ig"
    assert_empty MessageListBuilder.blacklisted_emails(CustomerProfile::BLACKLIST_SQL)
  end

  test "returns nil and creates nothing when everyone is blacklisted" do
    make_customer(email: "black@example.com", blacklisted: true)

    assert_no_difference "MessageList.count" do
      assert_nil build(%w[black@example.com])
    end
  end
  def make_churned(email:, products: [], ig: nil, name: "流失客")
    c = ShoplineCustomer.create!(shopline_id: SecureRandom.hex(12), email: email, instagram_account: ig, full_name: name)
    CustomerProfile.create!(shopline_customer_id: c.id, churned: true, churned_products: products)
    c
  end

  def build_for(product, emails)
    MessageListBuilder.create!(name: "測試名單", sent_on: Date.current, target_product: product, emails: emails)
  end

  test "excludes customers churned for the list's product only" do
    make_customer(email: "ok@example.com")
    make_churned(email: "met@example.com", products: ["代謝錠"], name: "代謝錠流失")

    met_list = build_for("代謝錠", %w[ok@example.com met@example.com])
    assert_equal ["ok@example.com"], met_list.recipients.pluck(:email)
    assert_includes met_list.source_note, "已排除已流失客人 1 人（代謝錠流失：代謝錠）"

    omni_list = build_for("全能", %w[ok@example.com met@example.com])
    assert_equal %w[met@example.com ok@example.com], omni_list.recipients.pluck(:email).sort
  end

  test "matches any product in a multi-product list and spreads via IG" do
    make_churned(email: "main@example.com", products: %w[全能 薑黃], ig: "Same_IG")
    make_customer(email: "alt@example.com", ig: "same_ig")
    make_customer(email: "ok@example.com")

    list = build_for("代謝錠、薑黃", %w[alt@example.com ok@example.com])
    assert_equal ["ok@example.com"], list.recipients.pluck(:email)
  end

  test "churned without products excludes from every list" do
    make_churned(email: "all@example.com")
    make_customer(email: "ok@example.com")

    list = build_for("益生菌", %w[all@example.com ok@example.com])
    assert_equal ["ok@example.com"], list.recipients.pluck(:email)
  end

  test "unchecking churned clears churned products" do
    c = make_churned(email: "x@example.com", products: ["代謝錠"])
    profile = c.customer_profile
    profile.update!(churned: false)
    assert_equal [], profile.reload.churned_products
  end
end

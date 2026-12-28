# frozen_string_literal: true

require "test_helper"

class OldCustomerMaintenanceTest < ActiveSupport::TestCase
  def customer(name) = ShoplineCustomer.create!(email: "#{name}@example.com", full_name: name, membership_level: "黑卡")

  def schedule(c, keys, at)
    CustomerEatingSchedule.create!(shopline_customer: c, meals_per_day: 3, items: keys.map { |k| { "key" => k, "level" => "normal" } }).tap { |s| s.update_columns(updated_at: at) }
  end

  setup do
    CrmProduct.find_or_create_by!(key: "omnipotent") { |p| p.label = "全能"; p.status = "confirmed" }.update!(sql_pattern: "product_name LIKE '%全能%'")
    CrmProduct.find_or_create_by!(key: "turmeric") { |p| p.label = "薑黃"; p.status = "confirmed" }.update!(sql_pattern: "product_name LIKE '%薑黃%'")
  end

  test "皇冠跳過、沒表要問、問過等回覆、買新產品要更新、回訪日到了、已維護" do
    today = Date.new(2026, 12, 28)
    crown = customer("皇冠客")
    CrownMember.create!(shopline_customer_id: crown.id, tier: "gold", best_tier: "gold")
    todo = customer("沒表客")
    asked = customer("問過客")
    asked.create_customer_profile!(eating_asked_at: Time.zone.parse("2026-12-24 10:00"))
    upd = customer("要更新客")
    schedule(upd, ["omnipotent"], Time.zone.parse("2026-11-01"))
    ShoplineOrder.create!(order_number: "U1", email: upd.email, shopline_customer_id: upd.id, payment_status: "已付款",
                          total_amount: 3000, product_name: "薑黃3入", quantity: 1, order_date: Time.zone.parse("2026-12-27"))
    due = customer("到期客")
    schedule(due, [], Time.zone.parse("2026-11-01"))
    EatingFollowUp.create!(shopline_customer_id: due.id, product_key: "omnipotent", next_on: Date.new(2026, 12, 20))
    done = customer("已維護客")
    schedule(done, [], Time.zone.parse("2026-11-01"))
    EatingFollowUp.create!(shopline_customer_id: done.id, product_key: "omnipotent", next_on: Date.new(2027, 2, 1))

    st = OldCustomerMaintenance.call([crown, todo, asked, upd, due, done].map(&:id) + [nil], today)
    assert_equal %w[crown todo asked update due done], [crown, todo, asked, upd, due, done].map { |c| st[c.id].key }
    assert st[todo.id].can_mark_asked
    assert_includes st[asked.id].hint, "12/24 問過、還沒回"
    assert_includes st[upd.id].hint, "薑黃"
    assert_includes st[due.id].hint, "12/20"
  end
end

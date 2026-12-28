# frozen_string_literal: true

require "test_helper"

class OldCustomerMaintenanceTest < ActiveSupport::TestCase
  def customer(name) = ShoplineCustomer.create!(email: "#{name}@example.com", full_name: name, membership_level: "黑卡")

  test "皇冠跳過、沒吃法表要維護、回訪日到了要問候、回訪日還沒到先不打擾" do
    today = Date.new(2026, 12, 28)
    crown = customer("皇冠客")
    CrownMember.create!(shopline_customer_id: crown.id, tier: CrownMember::TIERS.keys.first, best_tier: CrownMember::TIERS.keys.first)
    todo = customer("沒表客")
    due = customer("到期客")
    CustomerEatingSchedule.create!(shopline_customer: due, meals_per_day: 3, items: [])
    EatingFollowUp.create!(shopline_customer_id: due.id, product_key: "omnipotent", next_on: Date.new(2026, 12, 20))
    done = customer("已維護客")
    CustomerEatingSchedule.create!(shopline_customer: done, meals_per_day: 3, items: [])
    EatingFollowUp.create!(shopline_customer_id: done.id, product_key: "omnipotent", next_on: Date.new(2027, 2, 1))
    no_date = customer("沒排日期")
    CustomerEatingSchedule.create!(shopline_customer: no_date, meals_per_day: 3, items: [])

    st = OldCustomerMaintenance.call([crown.id, todo.id, due.id, done.id, no_date.id, nil], today)
    assert_equal %w[crown todo due done done], [crown, todo, due, done, no_date].map { |c| st[c.id].key }
    assert_includes st[crown.id].hint, "跳過"
    assert_includes st[due.id].hint, "12/20"
    assert_includes st[done.id].hint, "2/1，先不要打擾"
  end
end

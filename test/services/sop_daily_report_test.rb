# frozen_string_literal: true

require "test_helper"

class SopDailyReportTest < ActiveSupport::TestCase
  def customer(name, level) = ShoplineCustomer.create!(email: "#{name}@example.com", full_name: name, membership_level: level)

  def order(c, no, at, amt)
    ShoplineOrder.create!(order_number: no, email: c.email, shopline_customer_id: c.id, payment_status: "已付款",
                          total_amount: amt, product_name: "全能12送1", quantity: 1, order_date: Time.find_zone("Asia/Taipei").parse(at))
  end

  test "照四個步驟回報：做了什麼、還剩誰" do
    travel_to Time.find_zone("Asia/Taipei").parse("2026-12-29 19:00") do
      user = User.create!(email: "sop@test.com", username: "婉鈞", password: "password123",
                          role: Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" })
      crown = customer("皇冠客", "銀卡")
      CrownMember.create!(shopline_customer_id: crown.id, tier: "gold", best_tier: "gold")
      CrownFollowUp.create!(shopline_customer: crown, user: user, situation: "no_reply", next_follow_up_on: Date.new(2026, 12, 31))

      asked = customer("黑卡問過", "黑卡")
      order(asked, "B1", "2026-12-28 10:00", 3_000)
      CustomerProfile.find_or_create_by!(shopline_customer_id: asked.id).update!(eating_asked_at: Time.current)
      todo = customer("金卡沒動", "金卡")
      order(todo, "B2", "2026-12-28 11:00", 2_000)

      big1 = customer("破萬傳了", "銀卡")
      order(big1, "H1", "2026-12-28 12:00", 12_000)
      CustomerProfile.find_or_create_by!(shopline_customer_id: big1.id).update!(eating_asked_at: Time.current)
      big2 = customer("破萬沒傳", "白卡")
      order(big2, "H2", "2026-12-28 13:00", 15_000)

      s1, s2, s3, s4 = SopDailyReport.call(Date.new(2026, 12, 29))
      assert_equal 1, s1[:processed]
      assert_equal({ "暫時沒回覆" => 1 }, s1[:by_situation])
      assert_equal [{ name: "黑卡問過", how: "已詢問吃法時間" }], s2[:done_today]
      assert_equal ["金卡沒動"], s2[:still_todo].map { |x| x[:name] }
      assert_equal ["破萬傳了"], s3[:messaged_waiting_reply].map { |x| x[:name] }
      assert_equal ["破萬沒傳"], s3[:not_contacted].map { |x| x[:name] }
      assert_equal "今天沒有名單", s4[:status]
    end
  end
end

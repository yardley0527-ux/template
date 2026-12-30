# frozen_string_literal: true

require "test_helper"

class CrownMembersFollowUpTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    @user = User.create!(email: "crown_fu@test.com", username: "crown_fu", password: "password123", role: role)
    sign_in @user
    CrmProduct.find_or_create_by!(key: "omnipotent") { |p| p.label = "全能"; p.status = "confirmed" }
               .update!(sql_pattern: "product_name LIKE '%全能%'")
    CrmRepurchaseCycleConfig.find_or_create_by!(product_key: "omnipotent", bottle_count: 12) { |c| c.median_days = 120; c.source = "manual" }

    @today = Time.current.in_time_zone("Asia/Taipei").to_date
    @month = @today.beginning_of_month
    @urgent = member("urgent@example.com", "快掉級客", missed: [@month << 1, @month].map { |d| d.strftime("%Y-%m") })
    @safe = member("safe@example.com", "穩定客", missed: [])
    @n = 0
  end

  def member(email, name, missed:)
    c = ShoplineCustomer.create!(email: email, full_name: name, instagram_account: "#{email.split('@').first}_ig")
    CrownMember.create!(shopline_customer: c, tier: "gold", best_tier: "gold", streak: 3, gold_longest: 3,
                        diamond_longest: 0, gold_months: [], diamond_months: [], missed_months: missed)
    c
  end

  def buy(c, date, name)
    @n += 1
    ShoplineOrder.create!(order_number: "FU#{@n}", email: c.email, shopline_customer_id: c.id, payment_status: "已付款",
                          total_amount: 20_000, product_name: name, quantity: 1, order_date: Time.zone.parse("#{date} 12:00"))
  end

  test "今天要跟進：從沒跟進過、本月沒達標就會掉級的人才出現，另外顯示準備資料" do
    buy(@urgent, (@today - 200).iso8601, "全能12")
    buy(@urgent, (@today - 80).iso8601, "全能12")

    get crown_members_path
    assert_response :success
    assert_includes response.body, "快掉級客"
    assert_not_includes response.body, "穩定客"
    assert_includes response.body, "還沒跟進過"
    assert_includes response.body, "全能 買過 2 次・約 120 天補一次"
    runout = (@today - 80 + 120).strftime("%-m/%-d")
    assert_includes response.body, "全能 12 瓶"
    assert_includes response.body, "約 #{runout} 吃完"
  end

  test "記錄跟進後離開今天的清單，日期到了再回來" do
    assert_difference -> { CrownFollowUp.count }, 1 do
      post crown_member_follow_ups_path(@urgent, view: "today"),
           params: { crown_follow_up: { situation: "stocked", reply: "還有很多", next_step: "月底再問", next_follow_up_on: (@today + 10).iso8601 } }
    end
    assert_redirected_to crown_members_path(view: "today")
    fu = CrownFollowUp.last
    assert_equal @user, fu.user
    assert_equal "還有很多", fu.reply

    get crown_members_path(view: "today")
    assert_select "#crown-#{@urgent.id}", 0
    assert_includes response.body, "今天要跟進的都處理完了"

    fu.update_columns(next_follow_up_on: @today)
    CrownFollowUp.create!(shopline_customer: @safe, situation: "no_reply", next_follow_up_on: @today - 1)
    get crown_members_path(view: "today")
    assert_includes response.body, "快掉級客"
    assert_includes response.body, "穩定客", "排過日期、日期到了的人不管有沒有掉級都要跟進"
    assert_includes response.body, "還有很多"
  end

  test "下次跟進日期必填，已下單可以不填" do
    assert_no_difference -> { CrownFollowUp.count } do
      post crown_member_follow_ups_path(@urgent), params: { crown_follow_up: { situation: "no_reply" } }
    end
    assert_match "請填下次跟進日期", flash[:alert]

    assert_difference -> { CrownFollowUp.count }, 1 do
      post crown_member_follow_ups_path(@urgent), params: { crown_follow_up: { situation: "ordered", next_follow_up_on: "" } }
    end
    get crown_members_path(view: "today")
    assert_select "#crown-#{@urgent.id}", 0
  end

  test "上次聯絡後又下單會提示" do
    CrownFollowUp.create!(shopline_customer: @urgent, situation: "running_low", next_follow_up_on: @today, created_at: 3.days.ago)
    buy(@urgent, @today.iso8601, "全能2")
    get crown_members_path(view: "today")
    assert_includes response.body, "上次聯絡後又下單了"
  end

  test "暫時沒回覆的建議日期：上一單＋她自己的補貨週期" do
    buy(@urgent, (@today - 70).iso8601, "全能2")
    buy(@urgent, (@today - 10).iso8601, "全能2")
    prep = CrownFollowUpPrep.call([@urgent], today: @today)[@urgent.id]
    assert_equal 60, prep[:cycle]
    assert_equal @today + 50, prep[:suggest]

    prep = CrownFollowUpPrep.call([@urgent], today: @today + 90)[@urgent.id]
    assert_equal @today + 97, prep[:suggest], "已經過了補貨日就 7 天後"
  end

  test "暫時沒回覆：第一次帶下一個上班日，第二次才照補貨週期" do
    fri = Date.new(2026, 12, 25)
    assert_equal Date.new(2026, 12, 29), CrownFollowUp.workdays_after(fri, 2), "週五沒回 → 下週二"
    assert_equal Date.new(2026, 12, 30), CrownFollowUp.workdays_after(Date.new(2026, 12, 28), 2)

    cycle = @today + 50
    date, hint = CrownFollowUp.no_reply_suggestion(nil, cycle, @today)
    assert_equal CrownFollowUp.workdays_after(@today, 1), date
    assert_match "第一次沒回", hint

    first = CrownFollowUp.create!(shopline_customer: @urgent, situation: "running_low", next_follow_up_on: @today)
    assert_equal CrownFollowUp.workdays_after(@today, 1), CrownFollowUp.no_reply_suggestion(first, cycle, @today).first

    again = CrownFollowUp.create!(shopline_customer: @urgent, situation: "no_reply", next_follow_up_on: @today)
    date, hint = CrownFollowUp.no_reply_suggestion(again, cycle, @today)
    assert_equal cycle, date
    assert_match "第二次沒回", hint

    get crown_members_path(view: "today")
    assert_includes response.body, "第二次沒回"
  end

  test "系統先判斷狀況：有一款兩週內吃完就選快吃完了，都還久就選還有很多" do
    buy(@urgent, (@today - 110).iso8601, "全能12")
    get crown_members_path(view: "today")
    assert_includes response.body, "系統判斷"
    assert_includes response.body, "快吃完了：全能 兩週內吃完或已吃完"
    assert_select "select.crown-situation option[selected][value=running_low]"

    j = CrownFollowUp.judge([{ label: "全能", runout_on: @today + 40 }], @today)
    assert_equal "stocked", j[:situation]
    assert_nil CrownFollowUp.judge([], @today)
  end

  test "卡片寫出還要記什麼；記完會算進今天已處理" do
    EatingFollowUp.create!(shopline_customer_id: @urgent.id, product_key: "omnipotent", next_on: @today - 1)
    get crown_members_path(view: "today")
    assert_includes response.body, "還要記才會離開今天的清單"
    assert_includes response.body, "跟進紀錄（右下"
    assert_includes response.body, "全能 的回訪紀錄"
    assert_includes response.body, "今天已處理 0 位"

    post crown_member_follow_ups_path(@urgent, view: "today"),
         params: { crown_follow_up: { situation: "stocked", next_follow_up_on: (@today + 10).iso8601 } }
    get crown_members_path(view: "today")
    assert_select "#crown-#{@urgent.id}", 1, "吃法表回訪還沒記，還在清單上"
    assert_not_includes response.body, "跟進紀錄（右下"

    EatingFollowUp.create!(shopline_customer_id: @urgent.id, product_key: "omnipotent", next_on: @today + 30)
    get crown_members_path(view: "today")
    assert_select "#crown-#{@urgent.id}", 0
    assert_includes response.body, "今天已處理 1 位"
  end

  test "最近 IG 私訊有一鍵打開 IG 對話；顯示不出來的訊息有說明" do
    @urgent.update!(instagram_account: "may.lin")
    conv = IgConversation.create!(account_key: "chloechao0527", conversation_id: "cv1", customer_igsid: "U9", customer_username: "may.lin")
    IgMessage.create!(ig_conversation: conv, message_id: "mm1", from_customer: false, text: IgMessage::OLD_PLACEHOLDER, sent_at: 1.day.ago)
    get crown_members_path(view: "today")
    assert_includes response.body, 'href="https://www.instagram.com/may.lin/"'
    assert_includes response.body, "CRM 顯示不出來，請到 IG 對話裡看"
  end

  test "跟進表單顯示客製吃法表做了沒" do
    get crown_members_path(view: "today")
    assert_includes response.body, "⚠️ 還沒做：私訊問完三件事後"
    assert_includes response.body, "另外也要做：<strong>客製吃法表還沒做</strong>"
  end

  test "黃金新規則試算頁：列出一個月滿 4 萬的新客，不改資料" do
    c = ShoplineCustomer.create!(full_name: "試算大單", email: "pv@x.com", membership_level: "銀卡")
    ShoplineOrder.create!(shopline_customer: c, order_number: "PV1", order_date: Time.current, total_amount: 45_000, payment_status: "已付款")
    get crown_rule_preview_path
    assert_response :success
    assert_includes response.body, "試算大單"
    assert_nil CrownMember.find_by(shopline_customer_id: c.id)
  end

  test "勾 IG 聯絡不到改用官方 LINE：存在客人資料、頁面顯示提示，可以取消" do
    post crown_member_line_contact_path(@urgent.id, view: "today"), params: { contact_via_line: "1" }
    assert_redirected_to "#{crown_members_path(view: 'today')}#crown-#{@urgent.id}"
    assert @urgent.reload.customer_profile.contact_via_line

    get crown_members_path
    assert_includes response.body, "這位客人請用<strong>官方 LINE</strong> 聯絡"

    post crown_member_line_contact_path(@urgent.id), params: { contact_via_line: "0" }
    assert_not @urgent.reload.customer_profile.contact_via_line
  end

  test "已跟進紀錄：列出今天記過跟進的客人和內容，別天的不列" do
    CrownFollowUp.create!(shopline_customer: @urgent, user: @user, situation: "running_low", reply: "薑黃快沒了", next_step: "1/5 再問", next_follow_up_on: @today + 7)
    CrownFollowUp.create!(shopline_customer: @safe, user: @user, situation: "stocked", next_follow_up_on: @today + 30, created_at: 3.days.ago)

    get crown_members_path
    assert_includes response.body, "看已跟進紀錄（今天 1 位）"

    get crown_follow_up_log_path
    assert_response :success
    assert_includes response.body, "快掉級客"
    assert_includes response.body, "薑黃快沒了"
    assert_includes response.body, "快吃完了 1 位"
    assert_not_includes response.body, "穩定客"

    get crown_follow_up_log_path(date: (@today - 3).iso8601)
    assert_includes response.body, "穩定客"
    assert_not_includes response.body, "快掉級客"
  end

  test "等客人回覆統計：今天要回看、還在等、第一次／第二次沒回，點名字只看這一位" do
    CrownFollowUp.create!(shopline_customer: @urgent, user: @user, situation: "no_reply", reply: "傳了補貨關心", next_follow_up_on: @today - 3, created_at: 3.days.ago)
    CrownFollowUp.create!(shopline_customer: @urgent, user: @user, situation: "no_reply", reply: "補傳一則", next_follow_up_on: @today)
    CrownFollowUp.create!(shopline_customer: @safe, user: @user, situation: "no_reply", reply: "問吃法", next_follow_up_on: @today + 1)

    w = CrownFollowUp.waiting_reply(@today)
    assert_equal [2, 1, 1, 1, 1], w.values_at(:total, :due, :waiting, :first, :second)

    get crown_members_path(view: "today")
    assert_includes response.body, "等客人回覆：還有 2 位沒回"
    assert_includes response.body, "今天要回看"
    assert_includes response.body, "問吃法"
    assert_includes response.body, "cid=#{@safe.id}"

    get crown_members_path(view: "today", wf: "second")
    assert_includes response.body, "補傳一則"
    assert_not_includes response.body, "問吃法"
    assert_includes response.body, "第二次沒回（等補貨日） 1"

    get crown_members_path(view: "gold", cid: @safe.id)
    assert_includes response.body, "只看這一位客人"
    assert_includes response.body, "穩定客"
    assert_not_includes response.body, "快掉級客"

    CrownFollowUp.create!(shopline_customer: @safe, user: @user, situation: "stocked", reply: "她回了", next_follow_up_on: @today + 30)
    assert_equal 1, CrownFollowUp.waiting_reply(@today)[:total], "回了就離開表"
  end

  test "等客人回覆：IG 有她的新訊息就標「她回了」排最前面" do
    f1 = CrownFollowUp.create!(shopline_customer: @urgent, user: @user, situation: "no_reply", reply: "官方傳的", next_follow_up_on: @today + 1, created_at: 2.hours.ago)
    CrownFollowUp.create!(shopline_customer: @safe, user: @user, situation: "no_reply", reply: "私人IG傳的", next_follow_up_on: @today + 1, created_at: 1.day.ago)

    conv = IgConversation.create!(account_key: "shengting_official", conversation_id: "c1", customer_igsid: "s1", customer_username: "urgent_ig")
    IgMessage.create!(ig_conversation: conv, message_id: "old", from_customer: true, text: "舊訊息", sent_at: 3.hours.ago)
    w = CrownFollowUp.waiting_reply(@today)
    assert_equal 0, w[:replied], "傳私訊之前的訊息不算"

    IgMessage.create!(ig_conversation: conv, message_id: "new", from_customer: true, text: "還有半瓶", sent_at: 1.hour.ago)
    acc = MuseAccount.create!(product_name: "Chloe IG", muse_name: "aespa")
    MuseRecord.create!(muse_account: acc, record_type: "IG私訊", external_id: "dm-safe", received_at: Time.current,
                       payload: { "ig_account" => "safe_ig", "last_message_at" => @today.to_s, "last_message_from" => "customer", "note" => "問清纖粉" })

    w = CrownFollowUp.waiting_reply(@today)
    assert_equal 2, w[:replied]
    assert_equal f1.id, w[:rows].first[:follow_up].id, "官方的時間較新排前面無所謂，兩位都在最前面"
    assert_equal "官方 @shengting_official", w[:rows].find { |r| r[:follow_up].id == f1.id }[:replied].where

    get crown_members_path(view: "today", wf: "replied")
    assert_includes response.body, "💬 她回了"
    assert_includes response.body, "還有半瓶"
    assert_includes response.body, "問清纖粉"
  end
end

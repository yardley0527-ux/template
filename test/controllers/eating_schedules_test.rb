# frozen_string_literal: true

require "test_helper"

class EatingSchedulesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    @user = User.create!(email: "eat_admin@test.com", username: "eat_admin", password: "password123", role: @role)
    sign_in @user
    { "omnipotent" => "全能", "metabolism" => "代謝錠", "turmeric" => "薑黃", "glutathione" => "穀胱甘肽" }.each do |k, l|
      CrmProduct.find_or_create_by!(key: k) { |p| p.label = l; p.status = "confirmed" }.update!(sql_pattern: "product_name LIKE '%#{l}%'")
    end
    @c = ShoplineCustomer.create!(email: "eat@example.com", full_name: "吃法客")
    ShoplineOrder.create!(order_number: "EAT1", email: @c.email, shopline_customer_id: @c.id, payment_status: "已付款",
                          total_amount: 9000, product_name: "預購-全能12送1", quantity: 1, order_date: 10.days.ago)
    ShoplineOrder.create!(order_number: "EAT2", email: @c.email, shopline_customer_id: @c.id, payment_status: "已付款",
                          total_amount: 3000, product_name: "代謝錠3入", quantity: 1, order_date: 400.days.ago)
  end

  def plan_for(meals, items, exercise: false)
    EatingSchedulePlan.new(CustomerEatingSchedule.new(meals_per_day: meals, exercise: exercise, items: items))
  end

  def slot_text(plan) = plan.slots.to_h { |s| [s.label, s.entries.map { |e| "#{e.label}#{e.qty}" }] }

  test "第一次打開：最近有買只標提示、不預勾（目前有在吃要同事確認），草稿不能列印" do
    get customer_eating_schedule_path(@c)
    assert_response :success
    assert_select "input[name='schedule[keys][]'][value=omnipotent]:not([checked])"
    assert_includes response.body, "最近有買"
    assert_includes response.body, "跟客人確認後再勾"
    assert_includes response.body, "系統先排的草稿"

    get print_customer_eating_schedule_path(@c)
    assert_redirected_to customer_eating_schedule_path(@c)
  end

  test "三餐 vs 兩餐排出來不一樣（重點是吃幾餐）" do
    items = %w[omnipotent metabolism turmeric glutathione].map { |k| { "key" => k, "level" => "normal" } }
    three = slot_text(plan_for(3, items))
    assert_equal ["全能4", "代謝錠5"], three["早餐飯後"]
    assert_equal ["薑黃2", "代謝錠5"], three["午餐飯後"]
    assert_equal ["薑黃2", "代謝錠5"], three["晚餐飯後"]
    assert_equal ["穀胱甘肽1"], three["睡前"]
    assert_nil three["起床空腹"]

    two = slot_text(plan_for(2, items))
    assert_equal ["代謝錠5"], two["起床空腹"] # 兩餐的人代謝錠補一次在起床，一天還是 3 次
    assert_equal ["全能4", "薑黃2", "代謝錠5"], two["第一餐飯後"]
    assert_equal ["薑黃2", "代謝錠5"], two["第二餐飯後"]
  end

  test "加強版和運動：肉鹼留一顆到運動前" do
    p = slot_text(plan_for(3, [{ "key" => "omnipotent", "level" => "strong" }, { "key" => "carnitine", "level" => "strong" }], exercise: true))
    assert_equal ["全能6", "肉鹼2"], p["早餐飯後"]
    assert_equal ["肉鹼1"], p["運動前"]
  end

  test "儲存後可以列印，表上有時間、客服補充和給客人的話；皇冠頁顯示已做" do
    patch customer_eating_schedule_path(@c), params: { schedule: {
      meals_per_day: "2", times: { m1: "11:30", bed: "23:30" },
      keys: %w[omnipotent glutathione hacked], levels: { omnipotent: "strong" },
      item_notes: { omnipotent: "她容易忘，放包包" }, note: "有問題私訊 Chloe" } }
    assert_redirected_to customer_eating_schedule_path(@c)
    s = @c.reload.customer_eating_schedule
    assert_equal 2, s.meals_per_day
    assert_equal %w[omnipotent glutathione], s.item_keys
    assert_equal @user, s.updated_by

    get print_customer_eating_schedule_path(@c)
    assert_response :success
    body = response.body
    assert_includes body, "吃法客 的專屬補充時間表"
    assert_includes body, "一天 2 餐"
    assert_includes body, "第一餐飯後"
    assert_includes body, "11:30"
    assert_includes body, "全能 6 顆"
    assert_includes body, "她容易忘，放包包"
    assert_includes body, "有問題私訊 Chloe"
    assert_not_includes body, "page-sidebar" # 列印頁不套後台版面

    CrownMember.create!(shopline_customer: @c, tier: "gold", best_tier: "gold", streak: 3, gold_longest: 3,
                        diamond_longest: 0, gold_months: [], diamond_months: [], missed_months: [])
    get crown_members_path(view: "gold")
    assert_includes response.body, "已做（"
  end

  test "回訪紀錄的說明照客人身分寫：皇冠會員出現在今天要跟進，其他人出現在回訪日到了分頁" do
    get customer_eating_schedule_path(@c)
    assert_includes response.body, "回訪日到了（非皇冠）」分頁"
    CrownMember.create!(shopline_customer_id: @c.id, tier: "gold", best_tier: "gold")
    get customer_eating_schedule_path(@c)
    assert_includes response.body, "（她是皇冠會員）"
  end

  test "只有客戶或皇冠會員頁權限的人能用" do
    sign_out @user
    role = Role.create!(key: "cs_eat", name: "客服")
    u = User.create!(email: "eat_cs@test.com", username: "eat_cs", password: "password123", role: role)
    sign_in u
    get customer_eating_schedule_path(@c)
    assert_redirected_to root_path

    role.page_permissions.create!(controller_name: "customers")
    get customer_eating_schedule_path(@c)
    assert_response :success
  end

  test "表格可以直接改、加列、刪列；按依設定重新排會回到系統排的；沒動表格只改餐數會跟著重排" do
    patch customer_eating_schedule_path(@c), params: { schedule: { meals_per_day: "3", keys: %w[omnipotent] } }
    s = @c.reload.customer_eating_schedule
    assert_not s.customized?
    auto = s.table_rows

    # 沒動表格、只改成兩餐 → 還是自動，跟著變成「第一餐」
    patch customer_eating_schedule_path(@c), params: { was_auto: "1", shown_rows: auto.to_json, shown_tips: s.tip_lines.join("\n"),
      schedule: { meals_per_day: "2", keys: %w[omnipotent], rows: auto.each_with_index.to_h { |r, i| [i.to_s, r] }, tips: s.tip_lines.join("\n") } }
    s.reload
    assert_not s.customized?
    assert_equal "第一餐飯後", s.table_rows.first["when"]

    # 客服改內容、加一列、刪一列、改小提醒
    patch customer_eating_schedule_path(@c), params: { was_auto: "1", shown_rows: s.table_rows.to_json, shown_tips: s.tip_lines.join("\n"),
      schedule: { meals_per_day: "2", keys: %w[omnipotent], tips: "全能：早餐後吃，配溫水\n有問題找 Chloe",
        rows: { "0" => { when: "第一餐飯後", time: "10:00", what: "全能 2 顆、維他命 1 顆", delete: "0" },
                "1" => { when: "下午點心後", time: "15:00", what: "全能 2 顆" },
                "2" => { when: "不要這列", what: "x", delete: "1" } } } }
    s.reload
    assert s.customized?
    assert_equal [{ "when" => "第一餐飯後", "time" => "10:00", "what" => "全能 2 顆、維他命 1 顆" },
                  { "when" => "下午點心後", "time" => "15:00", "what" => "全能 2 顆" }], s.table_rows
    get print_customer_eating_schedule_path(@c)
    assert_includes response.body, "下午點心後"
    assert_includes response.body, "維他命 1 顆"
    assert_includes response.body, "有問題找 Chloe"
    assert_not_includes response.body, "不要這列"

    # 客服改過之後再存（沒動表格）→ 保留客服的
    patch customer_eating_schedule_path(@c), params: { was_auto: "0", shown_rows: s.table_rows.to_json, shown_tips: s.tip_lines.join("\n"),
      schedule: { meals_per_day: "3", keys: %w[omnipotent], rows: s.table_rows.each_with_index.to_h { |r, i| [i.to_s, r] }, tips: s.tip_lines.join("\n") } }
    assert_equal "下午點心後", s.reload.table_rows.last["when"]

    patch customer_eating_schedule_path(@c), params: { regenerate: "1", schedule: { meals_per_day: "3", keys: %w[omnipotent] } }
    s.reload
    assert_not s.customized?
    assert_equal "早餐飯後", s.table_rows.first["when"]
  end

  test "草稿可以直接按「儲存並列印」" do
    get customer_eating_schedule_path(@c)
    assert_select "button[name=then_print][form=es-form]"
    patch customer_eating_schedule_path(@c), params: { then_print: "1", schedule: { meals_per_day: "3", keys: %w[omnipotent] } }
    assert_redirected_to print_customer_eating_schedule_path(@c)
    follow_redirect!
    assert_includes response.body, "回去修改"
  end

  test "吃法表後面附產品 DM（正反兩張），可以取消某個產品的 DM；預覽看得到縮圖" do
    patch customer_eating_schedule_path(@c), params: { then_print: "1", schedule: {
      meals_per_day: "3", keys: %w[omnipotent glutathione], dms_submitted: "1", dms: %w[omnipotent] } }
    follow_redirect!
    body = response.body
    assert_includes body, "/eating_dm/omnipotent-1.jpg"
    assert_includes body, "/eating_dm/omnipotent-2.jpg"
    assert_not_includes body, "/eating_dm/glutathione-1.jpg"
    assert_includes body, "/eating_dm/omnipotent-3.jpg"
    assert_includes body, "吃法表 1 頁＋DM／吃法卡 3 頁"

    get customer_eating_schedule_path(@c)
    assert_select ".es-dm-thumbs img", 3
    assert_select "input[name='schedule[dms][]'][value=omnipotent][checked]"
    assert_select "input[name='schedule[dms][]'][value=glutathione]:not([checked])"
    assert_equal %w[1 2 3].map { |n| "/eating_dm/collagen-#{n}.jpg" }, EatingSchedulePlan.dm_images("collagen")
    assert_equal %w[1 2].map { |n| "/eating_dm/turmeric-#{n}.jpg" }, EatingSchedulePlan.dm_images("turmeric") # 薑黃沒有吃法卡
  end

  test "代謝錠要隔 5 分鐘：表格拆成下一列；清纖粉可以選排在哪一餐，小提醒跟著改" do
    sch = CustomerEatingSchedule.new(meals_per_day: 3, items: [{ "key" => "omnipotent", "level" => "normal" }, { "key" => "metabolism", "level" => "normal" },
                                                              { "key" => "cleanse_powder", "level" => "normal", "meal" => "2" }])
    rows = sch.table_rows
    i = rows.index { |r| r["when"] == "早餐飯後" }
    assert_equal "全能 4 顆", rows[i]["what"]
    assert_equal({ "when" => "與上一項間隔 5 分鐘", "time" => "", "what" => "代謝錠 5 顆" }, rows[i + 1])
    assert_equal "清纖粉 1 包", rows.find { |r| r["when"] == "午餐前 30 分鐘" }["what"]
    assert_nil rows.find { |r| r["when"] == "晚餐前 30 分鐘" }
    assert(sch.tip_lines.any? { |l| l.include?("排在午餐前") })
    assert_empty sch.warnings
  end

  test "每日總量核對：兩餐只排 2 次代謝錠、手改數量都會提醒" do
    sch = CustomerEatingSchedule.new(meals_per_day: 2, items: [{ "key" => "metabolism", "level" => "normal" }],
                                     rows: [{ "when" => "第一餐飯後", "time" => "", "what" => "代謝錠 5 顆" },
                                            { "when" => "第二餐飯後", "time" => "", "what" => "代謝錠 7 顆" }])
    w = sch.warnings.join
    assert_includes w, "客人一天吃兩餐，目前排了 2 次"
    assert_includes w, "表上一天共 12 顆，日常規則是 15 顆"

    get customer_eating_schedule_path(@c)
    assert_select "#es-check"
  end

  test "回訪紀錄按品項記，只有同事看得到；排的回訪日到了會進皇冠今天要跟進" do
    post customer_eating_follow_ups_path(@c), params: { follow_up: { product_key: "omnipotent", usage_note: "有固定吃，還有 8 瓶",
                                                                     next_step: "依用量排下次關心", restock_status: "waiting", next_on: Date.current.to_s } }
    assert_redirected_to customer_eating_schedule_path(@c, anchor: "fu-omnipotent")
    f = EatingFollowUp.last
    assert_equal ["omnipotent", "waiting", @user.id], [f.product_key, f.restock_status, f.user_id]

    post customer_eating_follow_ups_path(@c), params: { follow_up: { product_key: "omnipotent" } }
    assert_equal 1, EatingFollowUp.count # 全空不記

    get customer_eating_schedule_path(@c)
    assert_includes response.body, "有固定吃，還有 8 瓶"
    assert_includes response.body, "補貨：待回覆"

    CustomerEatingSchedule.create!(shopline_customer: @c, meals_per_day: 3, items: [{ "key" => "omnipotent", "level" => "normal" }])
    get print_customer_eating_schedule_path(@c)
    assert_not_includes response.body, "有固定吃，還有 8 瓶" # 客人版不會出現
  end
end

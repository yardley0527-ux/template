require "test_helper"

class IgBroadcastsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    admin_role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    @user = User.create!(email: "igb@test.com", username: "igb", password: "password123", role: admin_role)
    sign_in @user
    @c = IgConversation.create!(account_key: "chloechao0527", conversation_id: "c1", customer_igsid: "U1", customer_username: "katrina")
    @c.ig_messages.create!(message_id: "m1", from_customer: true, text: "+1", sent_at: 1.hour.ago, story_reply: true)
    @c.refresh_state!
    @tpl = IgBroadcastTemplate.create!(account_key: "chloechao0527", name: "ROOTON", parts: [{ "type" => "text", "text" => "團購連結在這" }])
  end

  test "列出回 +1 的人和模板內容" do
    get ig_broadcasts_path
    assert_response :success
    assert_includes response.body, "@katrina"
    assert_includes response.body, "可以發"
    assert_includes response.body, "團購連結在這"
    assert_includes response.body, "用「ROOTON」發給勾選的人"
  end

  test "發送：建立紀錄、排入背景發送，只發勾選且可以發的人" do
    assert_enqueued_with(job: IgBroadcastJob) do
      post ig_broadcasts_path, params: { template_id: @tpl.id, keyword: "+1", hours: 24, story_only: "1", igsids: %w[U1 NOPE] }
    end
    b = IgBroadcast.last
    assert_equal ["U1"], b.recipients.pluck(:igsid)
    assert_equal @user, b.created_by
    assert_redirected_to ig_broadcast_path(b)
    follow_redirect!
    assert_includes response.body, "等待發送"
  end

  test "停止發送：等待中的人改成已停止，之後又會列為可以發" do
    post ig_broadcasts_path, params: { template_id: @tpl.id, keyword: "+1", hours: 24, story_only: "1", igsids: %w[U1] }
    b = IgBroadcast.last
    get ig_broadcast_path(b)
    assert_includes response.body, "停止發送"
    post stop_ig_broadcast_path(b)
    assert_equal ["stopped"], b.recipients.pluck(:status)
    assert_equal "done", b.reload.status
    IgBroadcasts::Sender.call(b, client: Object.new) # 停止後不會再發（假 client 被呼叫會壞掉）
    get ig_broadcasts_path
    assert_includes response.body, "可以發"
  end

  test "預設只列可以發的人、每頁 50 位，已發過的在「全部」" do
    60.times do |i|
      c = IgConversation.create!(account_key: "chloechao0527", conversation_id: "p#{i}", customer_igsid: "P#{i}", customer_username: "pp#{i}")
      c.ig_messages.create!(message_id: "pm#{i}", from_customer: true, text: "+1", sent_at: 30.minutes.ago, story_reply: true)
      c.refresh_state!
    end
    b = IgBroadcast.create!(account_key: "chloechao0527", ig_broadcast_template: @tpl, template_name: "ROOTON", parts: @tpl.parts, keyword: "+1", created_by: @user)
    b.recipients.create!(ig_conversation: @c, igsid: "U1", username: "katrina", status: "sent", sent_at: Time.current)
    get ig_broadcasts_path
    assert_includes response.body, "可以發（60）"
    assert_includes response.body, "第 1／2 頁"
    assert_equal 50, response.body.scan('class="pick"').size
    assert_not_includes response.body, "@katrina"
    get ig_broadcasts_path(page: 2)
    assert_equal 10, response.body.scan('class="pick"').size
    get ig_broadcasts_path(view: "all", page: 2)
    assert_includes response.body, "@katrina"
  end

  test "切換模板時用模板自己的關鍵字，+1 的人不會出現在 55 模板" do
    t55 = IgBroadcastTemplate.create!(account_key: "chloechao0527", name: "動態留言 55", keyword: "55", story_only: false, parts: [{ "type" => "text", "text" => "全能" }])
    get ig_broadcasts_path(template_id: t55.id)
    assert_not_includes response.body, "@katrina"
    assert_includes response.body, 'value="55"'
    get ig_broadcasts_path(template_id: @tpl.id)
    assert_includes response.body, "@katrina"
    c = IgConversation.create!(account_key: "chloechao0527", conversation_id: "c55", customer_igsid: "U55", customer_username: "fifty")
    c.ig_messages.create!(message_id: "m55", from_customer: true, text: "55", sent_at: 2.hours.ago, story_reply: true)
    c.ig_messages.create!(message_id: "m56", from_customer: false, text: "嗨", sent_at: 1.hour.ago)
    c.refresh_state!
    get ig_broadcasts_path(template_id: t55.id)
    assert_includes response.body, "回「55」後 Chloe 已私訊過他"
  end

  test "沒勾人不會發" do
    post ig_broadcasts_path, params: { template_id: @tpl.id, keyword: "+1", igsids: [] }
    assert_equal 0, IgBroadcast.count
  end

  test "新增和編輯模板" do
    post create_template_ig_broadcasts_path, params: { name: "新模板", texts: ["第一則", "", "[圖片] https://img/a.jpg"] }
    t = IgBroadcastTemplate.find_by(name: "新模板")
    assert_equal 2, t.parts.size
    patch update_template_ig_broadcast_path(t), params: { name: "新模板", texts: ["改過"], keyword: "55", story_only: "0" }
    assert_equal ["55", false], [t.reload.keyword, t.story_only]
    assert_equal [{ "type" => "text", "text" => "改過" }], t.reload.parts
    get edit_template_ig_broadcast_path(t)
    assert_response :success
    assert_includes response.body, "↑ 往上"
    assert_includes response.body, "換成圖片"
    assert_includes response.body, "＋ 加一張圖片"
  end

  test "編輯模板時可以在任一格直接上傳圖片" do
    file = Rack::Test::UploadedFile.new(StringIO.new("fakepng"), "image/png", original_filename: "a.png")
    orig = IgBroadcastsController.instance_method(:upload_image)
    IgBroadcastsController.define_method(:upload_image) { |_path| "https://img/new.png" }
    begin
      post upload_template_image_ig_broadcasts_path, params: { image: file }
    ensure
      IgBroadcastsController.define_method(:upload_image, orig)
      IgBroadcastsController.send(:private, :upload_image)
    end
    assert_response :success
    assert_equal "https://img/new.png", JSON.parse(response.body)["url"]

    post upload_template_image_ig_broadcasts_path, params: {}
    assert_response :unprocessable_entity
  end

  test "模板區塊上方有新增模板按鈕" do
    t = IgBroadcastTemplate.create!(account_key: "chloechao0527", name: "A", parts: [{ "type" => "text", "text" => "hi" }])
    get ig_broadcasts_path(template_id: t.id)
    assert_includes response.body, "＋ 新增模板"
    assert_includes response.body, "編輯這個模板（加文字／圖片）"
  end

  test "非 admin 沒權限不能進" do
    sign_out @user
    sign_in User.create!(email: "s@test.com", username: "s", password: "password123", role: Role.find_or_create_by!(key: "social") { |r| r.name = "Social" })
    get ig_broadcasts_path
    assert_redirected_to root_path
  end
end

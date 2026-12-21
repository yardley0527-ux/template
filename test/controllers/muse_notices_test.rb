# frozen_string_literal: true

require "test_helper"

class MuseNoticesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @a = MuseAccount.create!(product_name: "膠原蛋白", muse_name: "Ning")
    @b = MuseAccount.create!(product_name: "清纖粉", muse_name: "Kim")
    @auth_a = { "Authorization" => "Bearer #{@a.webhook_token}", "CONTENT_TYPE" => "application/json" }
    @auth_b = { "Authorization" => "Bearer #{@b.webhook_token}", "CONTENT_TYPE" => "application/json" }
    @all = MuseNotice.create!(title: "全部", body: "大家都要看")
    @only_b = MuseNotice.create!(title: "只給清纖粉", body: "私訊改彙總", target_account_ids: [@b.id])
    @off = MuseNotice.create!(title: "停用", body: "x", active: false)
  end

  test "金鑰錯誤回 401" do
    get "/muse/notices", headers: { "Authorization" => "Bearer #{'x' * 40}" }
    assert_response :unauthorized
  end

  test "只讀得到給自己且啟用中的公告，讀取會記錄" do
    get "/muse/notices", headers: @auth_a
    assert_response :ok
    assert_equal ["全部"], response.parsed_body["notices"].map { |n| n["title"] }
    ack = MuseNoticeAck.find_by(muse_notice: @all, muse_account: @a)
    assert ack.first_read_at
    assert_nil ack.status

    get "/muse/notices", headers: @auth_b
    assert_equal ["全部", "只給清纖粉"], response.parsed_body["notices"].map { |n| n["title"] }
  end

  test "回報狀態：中英文都收、不是給自己的公告擋掉" do
    post "/muse/notices/ack", params: { notice_id: @only_b.id, status: "卡住", note: "平台規則不允許" }.to_json, headers: @auth_b
    assert_response :ok
    ack = MuseNoticeAck.find_by(muse_notice: @only_b, muse_account: @b)
    assert_equal "blocked", ack.status
    assert_equal "平台規則不允許", ack.note

    post "/muse/notices/ack", params: { notice_id: @only_b.id, status: "applied" }.to_json, headers: @auth_a
    assert_response :unprocessable_entity
    assert_nil MuseNoticeAck.find_by(muse_notice: @only_b, muse_account: @a)

    post "/muse/notices/ack", params: { acks: [{ notice_id: @all.id, status: "applied" }, { notice_id: @all.id, status: "亂寫" }] }.to_json, headers: @auth_a
    assert_response :ok
    body = response.parsed_body
    assert_equal false, body["ok"]
    assert_equal [true, false], body["results"].map { |r| r["ok"] }
    assert_equal "applied", MuseNoticeAck.find_by(muse_notice: @all, muse_account: @a).status

    get "/muse/notices", headers: @auth_a
    assert_equal "applied", response.parsed_body["notices"].first["my_status"]
  end

  test "後台：發布、看狀態、停用" do
    admin_role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "admin-mn@example.com", username: "admin_mn", password: "password123", role: admin_role)
    post "/muse_notices", params: { title: "新公告", body: "內容", target: "some", account_ids: [@a.id] }
    assert_redirected_to %r{/muse_notices}
    n = MuseNotice.find_by!(title: "新公告")
    assert_equal [@a.id], n.target_account_ids

    MuseNoticeAck.create!(muse_notice: @all, muse_account: @b, status: "blocked", note: "平台規則", status_at: Time.current, last_read_at: Time.current)
    get "/muse_notices"
    assert_response :ok
    assert_includes response.body, "平台規則"
    assert_includes response.body, "/muse/notices/ack"

    patch "/muse_notices/#{n.id}", params: { active: "0" }
    refute n.reload.active
  end
end

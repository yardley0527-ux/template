# frozen_string_literal: true

require "test_helper"

class MuseSyncStatusTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "ss@test.com", username: "ss", password: "password123", role: role)
    @account = MuseAccount.create!(product_name: "公司 Chloe IG", can_query_members: true)
    MuseSyncChannel.delete_all
    @daily = MuseSyncChannel.create!(name: "CRM｜每日破萬客人", frequency: "daily", due_hour: 12)
    @ads = MuseSyncChannel.create!(name: "Chloe｜廣告受眾", frequency: "daily", due_hour: 12, record_type: "廣告報告")
    @plan = MuseSyncChannel.create!(name: "Chloe｜貼文文案企劃", frequency: "as_needed")
  end

  test "聊天室名稱不看表情符號；過了時間沒送變紅；類型也算；沒登記的聊天室列出來；aespa 讀得到" do
    travel_to Time.find_zone("Asia/Taipei").parse("2026-12-29 15:00") do
      MuseRecord.ingest!(@account, { "type" => "工作紀錄", "id" => "w1", "room" => "💰 CRM｜每日破萬客人", "title" => "破萬 3 位" })
      MuseRecord.ingest!(@account, { "type" => "工作紀錄", "id" => "w2", "room" => "新的聊天室", "title" => "x" })

      rows, unknown = MuseSyncChannel.statuses
      st = rows.to_h { |r| [r[:channel].name, r[:status]] }
      assert_equal "ok", st["CRM｜每日破萬客人"]
      assert_equal "missing", st["Chloe｜廣告受眾"]
      assert_equal "idle", st["Chloe｜貼文文案企劃"]
      assert_equal ["新的聊天室"], unknown.map { |u| u[:name] }

      MuseRecord.ingest!(@account, { "type" => "廣告報告", "id" => "ad1", "title" => "日報" })
      assert_equal "ok", MuseSyncChannel.statuses.first.find { |r| r[:channel] == @ads }[:status]

      get muse_sync_channels_path
      assert_response :success
      assert_includes response.body, "今天已送"
      assert_includes response.body, "新的聊天室"

      @daily.update!(due_hour: 23)
      MuseRecord.delete_all
      get "/muse/sync_status", headers: { "Authorization" => "Bearer #{@account.webhook_token}" }
      body = response.parsed_body
      assert_equal ["Chloe｜廣告受眾"], body["missing"]
      assert_equal "waiting", body["channels"].find { |c| c["name"] == "CRM｜每日破萬客人" }["status"]

      get "/muse/crown_report", headers: { "Authorization" => "Bearer #{@account.webhook_token}" }
      assert_equal ["Chloe｜廣告受眾"], response.parsed_body.dig("sync_status", "missing")
    end
  end

  test "新增、修改、移除聊天室" do
    post muse_sync_channels_path, params: { muse_sync_channel: { name: "SEO流量策略中心", kind: "room", frequency: "weekly", due_hour: 12 } }
    c = MuseSyncChannel.find_by!(name: "SEO流量策略中心")
    patch muse_sync_channel_path(c), params: { muse_sync_channel: { frequency: "daily", due_hour: 18 } }
    assert_equal ["daily", 18], [c.reload.frequency, c.due_hour]
    delete muse_sync_channel_path(c)
    assert_nil MuseSyncChannel.find_by(id: c.id)
  end
end

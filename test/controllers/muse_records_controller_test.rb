# frozen_string_literal: true

require "test_helper"

class MuseRecordsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    admin_role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "muse@test.com", username: "muse", password: "password123", role: admin_role)
    @account = MuseAccount.create!(product_name: "測試產品")
    @account.muse_records.create!(title: "標題一", content: "內容一", payload: { "title" => "標題一" }, received_at: Time.current)
  end

  test "Muse 資料頁列出收到的資料，可依帳號篩選" do
    get muse_records_path(account_id: @account.id)
    assert_response :ok
    assert_includes response.body, "標題一"
  end

  test "帳號管理頁顯示接收網址與筆數，換新網址會換金鑰" do
    get muse_accounts_path
    assert_response :ok
    assert_includes response.body, "/muse/webhook/#{@account.webhook_token}"
    assert_includes response.body, "已收 1 筆"

    old = @account.webhook_token
    post regenerate_token_muse_account_path(@account)
    assert_not_equal old, @account.reload.webhook_token
  end
end

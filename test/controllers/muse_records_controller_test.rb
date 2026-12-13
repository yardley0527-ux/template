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

  test "IG 名單整理：拆出欄位、對到會員顯示姓名卡別訂單數，找不到的標找不到" do
    customer = ShoplineCustomer.create!(full_name: "王小美", instagram_account: "@Gina282189", membership_level: "黑卡")
    ShoplineOrder.create!(shopline_customer: customer, order_number: "A1", order_date: Date.new(2026, 10, 20))
    ShoplineOrder.create!(shopline_customer: customer, order_number: "A2", order_date: Date.new(2026, 11, 1))
    text = "IG帳號 @%s https://www.instagram.com/%s/ 最後訊息 2026-06-05 類型 詢問購買 備註 問現在可以買B群嗎 來源 @shengting.vitaminbczinc 未回覆私訊 待2027-01-13關心"
    %w[gina282189 nobody_here].each do |h|
      @account.muse_records.create!(record_type: "IG會員", title: "@#{h}", content: format(text, h, h), payload: {}, received_at: Time.current)
    end

    get ig_muse_records_path
    assert_response :ok
    body = response.body
    assert_includes body, "王小美"
    assert_includes body, "黑卡"
    assert_includes body, "問現在可以買B群嗎"
    assert_includes body, "2027/01/13"
    assert_includes body, "@shengting.vitaminbczinc"
    assert_includes body, "找不到"

    get ig_muse_records_path(member: "no")
    assert_not_includes response.body, "王小美"
  end
end

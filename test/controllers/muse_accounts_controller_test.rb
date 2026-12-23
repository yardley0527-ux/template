# frozen_string_literal: true

require "test_helper"

class MuseAccountsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    admin_role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "muse-admin@example.com", username: "museadmin", password: "password123", role: admin_role)
    @account = MuseAccount.create!(product_name: "全能B群", can_query_members: true)
    @other = MuseAccount.create!(product_name: "代謝錠")
  end

  test "帳號頁顯示可查會員勾選與今天已查數" do
    MuseMemberQuery.create!(muse_account: @account, endpoint: "批次查詢", ig_accounts: %w[a b], queried_count: 2, created_at: Time.current)
    get muse_accounts_path
    assert_response :ok
    assert_includes response.body, "可查會員"
    assert_includes response.body, "今天 2／#{MuseMemberQuery::DAILY_LIMIT}"
  end

  test "儲存時可以勾選／取消可查會員" do
    patch muse_account_path(@other), params: { muse_account: { product_name: "代謝錠", can_query_members: "1" } }
    assert @other.reload.can_query_members
    patch muse_account_path(@other), params: { muse_account: { product_name: "代謝錠", can_query_members: "0" } }
    assert_not @other.reload.can_query_members
  end

  test "可以存推薦碼並顯示在頁面" do
    patch muse_account_path(@other), params: { muse_account: { product_name: "代謝錠", referral_code: "ABC123" } }
    assert_equal "ABC123", @other.reload.referral_code
    get muse_accounts_path
    assert_includes response.body, 'value="ABC123"'
    patch muse_account_path(@other), params: { muse_account: { product_name: "代謝錠", referral_redeemed: "1" } }
    assert @other.reload.referral_redeemed
    patch muse_account_path(@other), params: { muse_account: { product_name: "代謝錠", referral_redeemed: "0" } }
    assert_not @other.reload.referral_redeemed
    @other.update!(referral_code: nil)
    @account.update!(referral_code: "FIRST1")
    get muse_accounts_path
    rows = response.body.scan(/id="muse-(\d+)"/).flatten.map(&:to_i)
    assert_equal [@other.id, @account.id], rows
  end

  test "查會員紀錄頁列出查詢，可依帳號篩選" do
    MuseMemberQuery.create!(muse_account: @account, endpoint: "批次查詢", ig_accounts: %w[fish00713 gina282189],
                            queried_count: 2, found_count: 1, ip: "1.2.3.4", created_at: Time.current)
    get queries_muse_accounts_path(account_id: @account.id)
    assert_response :ok
    assert_includes response.body, "fish00713、gina282189"
    assert_includes response.body, "1／2 個"
  end
end

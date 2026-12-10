# frozen_string_literal: true

require "test_helper"

class ChloeRepliesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    @user = User.create!(email: "chloe-reply@test.com", username: "chloe_reply", password: "password123", role: role)
    sign_in @user
  end

  test "回覆產生中：不用 meta 整頁重新整理（會清掉正在打的問題），改成問題框空白時才重新整理" do
    ReplyDraft.create!(question: "怎麼吃", created_by_user_id: @user.id, status: "generating")
    get chloe_replies_path
    assert_response :ok
    assert_not_includes response.body, %(http-equiv="refresh")
    assert_includes response.body, "window.location.reload()"
    assert_select "textarea#question"
  end

  test "沒有產生中的回覆就不會自動重新整理" do
    get chloe_replies_path
    assert_response :ok
    assert_not_includes response.body, "window.location.reload()"
  end
end

# frozen_string_literal: true

require "test_helper"

class MessageListsBuilderTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.create!(key: "crm", name: "CRM")
    PagePermission.create!(role: role, controller_name: "message_lists")
    @user = User.create!(email: "builder@test.com", username: "builder_crm", password: "password123", role: role)
    sign_in @user
    ShoplineCustomer.create!(email: "amy@x.com", full_name: "Amy", membership_level: "黑卡")
  end

  test "送出需求→Claude 撈好草稿→確認建立名單" do
    get builder_message_lists_path
    assert_response :success
    assert_includes response.body, "送出給 Claude"

    assert_difference -> { ListRequest.count }, 1 do
      post builder_request_message_lists_path, params: { description: "買過全能 5 瓶以上的黑卡", sent_on: "2027-01-10", target_product: "全能" }
    end
    req = ListRequest.last
    assert_equal ["pending", @user], [req.status, req.user]

    req.update!(status: "ready", emails: ["amy@x.com"], segments: { "amy@x.com" => "全能 5 瓶" }, summary: "符合 3 人，排除黑名單 2 人")
    get builder_message_lists_path(request_id: req.id)
    assert_includes response.body, "符合 3 人，排除黑名單 2 人"
    assert_includes response.body, "Amy"
    assert_includes response.body, "建立名單（1 人）"

    assert_difference -> { MessageList.count }, 1 do
      post builder_create_message_list_path(req), params: { name: "全能黑卡 1/10" }
    end
    list = MessageList.last
    assert_redirected_to message_list_path(list)
    assert_equal ["全能黑卡 1/10", Date.new(2027, 1, 10), "全能", "manual"], [list.name, list.sent_on, list.target_product, list.source]
    assert_equal "全能 5 瓶", list.recipients.first.segment
    assert_equal ["created", list], [req.reload.status, req.message_list]
  end

  test "退回重撈會清掉草稿、留下意見" do
    req = ListRequest.create!(user: @user, description: "代謝錠新客", sent_on: Date.new(2027, 1, 10), target_product: "代謝錠",
                              status: "ready", emails: ["amy@x.com"], summary: "x")
    post builder_send_back_message_list_path(req), params: { feedback: "只要 12 月的" }
    req.reload
    assert_equal ["pending", [], nil], [req.status, req.emails, req.summary]
    assert_includes req.feedback, "只要 12 月的"
  end

  test "沒填完整不會送出" do
    assert_no_difference -> { ListRequest.count } do
      post builder_request_message_lists_path, params: { description: "", sent_on: "2027-01-10", target_product: "全能" }
    end
  end
end

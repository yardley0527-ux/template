# frozen_string_literal: true

require "test_helper"

class MuseWebhookControllerTest < ActionDispatch::IntegrationTest
  setup { @account = MuseAccount.create!(product_name: "測試產品") }

  def deliver(body, token: @account.webhook_token)
    post "/muse/webhook/#{token}", params: body.to_json, headers: { "CONTENT_TYPE" => "application/json" }
  end

  test "建立帳號時自動產生金鑰" do
    assert_equal 40, @account.webhook_token.length
  end

  test "金鑰錯誤回 401、不存資料" do
    assert_no_difference -> { MuseRecord.count } do
      deliver({ title: "x" }, token: "0" * 40)
    end
    assert_response :unauthorized
  end

  test "收一筆：抽出標題內容類型、原始 JSON 整包存，記下最後收到時間" do
    deliver({ id: "m1", type: "客人提問", title: "可以空腹吃嗎", content: "飯後吃比較好", extra: { a: 1 } })
    assert_response :ok
    assert_equal 1, response.parsed_body["received"]

    r = @account.muse_records.last
    assert_equal ["m1", "客人提問", "可以空腹吃嗎", "飯後吃比較好"], [r.external_id, r.record_type, r.title, r.content]
    assert_equal({ "a" => 1 }, r.payload["extra"])
    assert @account.reload.last_received_at
  end

  test "多筆一次送；同 id 重送只更新不重複" do
    deliver({ records: [{ id: "a", content: "1" }, { id: "b", content: "2" }] })
    assert_equal 2, @account.muse_records.count

    assert_no_difference -> { MuseRecord.count } do
      deliver([{ id: "a", content: "1 改" }])
    end
    assert_equal "1 改", @account.muse_records.find_by(external_id: "a").content
  end

  test "沒有 id 的每次都新增；壞 JSON 回 400；空的回 422" do
    deliver({ content: "沒 id" })
    deliver({ content: "沒 id" })
    assert_equal 2, @account.muse_records.count

    post "/muse/webhook/#{@account.webhook_token}", params: "{壞掉", headers: { "CONTENT_TYPE" => "application/json" }
    assert_response :bad_request

    deliver({})
    assert_response :unprocessable_entity
  end

  test "換新金鑰後舊網址失效" do
    old = @account.webhook_token
    @account.regenerate_webhook_token!
    deliver({ content: "x" }, token: old)
    assert_response :unauthorized
  end

  test "網址不帶金鑰、改用 Bearer 或 X-Muse-Token Header 也能送" do
    post "/muse/webhook", params: { content: "bearer" }.to_json,
         headers: { "CONTENT_TYPE" => "application/json", "Authorization" => "Bearer #{@account.webhook_token}" }
    assert_response :ok
    post "/muse/webhook", params: { content: "header" }.to_json,
         headers: { "CONTENT_TYPE" => "application/json", "X-Muse-Token" => @account.webhook_token }
    assert_response :ok
    assert_equal %w[bearer header], @account.muse_records.order(:id).pluck(:content)

    post "/muse/webhook", params: { content: "x" }.to_json,
         headers: { "CONTENT_TYPE" => "application/json", "Authorization" => "Bearer wrong" }
    assert_response :unauthorized
  end
end

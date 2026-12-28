# frozen_string_literal: true

require "test_helper"

class MuseAdReportsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    admin_role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "ads@test.com", username: "ads", password: "password123", role: admin_role)
    @account = MuseAccount.create!(product_name: "aespa")
  end

  def deliver(body)
    post "/muse/webhook/#{@account.webhook_token}", params: body.to_json, headers: { "CONTENT_TYPE" => "application/json" }
    assert_response :ok
  end

  def report(id, kind, period, spend)
    { type: "廣告報告", id: id, period_type: kind, period: period, summary: "上週花了 3.2 萬",
      account: { spend: spend, impressions: 192_909, link_clicks: 13_869, follows: 268, female_spend_share: 88.8, male_spend_share: 11.1 },
      campaigns: [
        { campaign: "再行銷媽媽 PDRN", layer: "再行銷（測試）", status: "進行中", spend: 3740, follows: 104, male_impr_share: 0, note: "成本沒變貴" },
        { campaign: "1211發光廣告", layer: "舊活動", status: "已暫停", spend: 8169, follows: 84, purchases: 1, purchase_value: nil, male_impr_share: 42 }
      ],
      ads: [{ ad_name: "媽媽PDRN-素材A", campaign: "再行銷媽媽 PDRN", spend: 1900, follows: 60, image_url: "https://example.com/a.jpg" },
            { ad_name: "沒圖的廣告", campaign: "1211發光廣告", spend: 500 }] }
  end

  test "沒有報告時說明怎麼送" do
    get ad_reports_muse_records_path
    assert_response :ok
    assert_includes response.body, "還沒有收到週報"
  end

  test "顯示最新週報：數字、廣告圖、購買金額沒回傳；可切到日報" do
    deliver(report("w1", "週報", "2026-12-14 至 2026-12-20", 20_000))
    deliver(report("w2", "週報", "2026-12-21 至 2026-12-27", 31_968))
    deliver(report("d1", "日報", "2026-12-27", 4_500))

    get ad_reports_muse_records_path(kind: "週報")
    assert_response :ok
    body = response.body
    assert_includes body, "NT$31,968"
    assert_includes body, 'src="https://example.com/a.jpg"'
    assert_includes body, "媽媽PDRN-素材A"
    assert_includes body, "沒有素材圖"
    assert_includes body, "沒回傳"
    assert_includes body, "NT$36"  # 3740 / 104

    get ad_reports_muse_records_path(kind: "日報")
    assert_includes response.body, "NT$4,500"

    w1 = MuseRecord.find_by(external_id: "w1")
    get ad_reports_muse_records_path(kind: "週報", report_id: w1.id)
    assert_includes response.body, "NT$20,000"
  end
end

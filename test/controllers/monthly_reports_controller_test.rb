# frozen_string_literal: true

require "test_helper"

class MonthlyReportsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "顯示兩張表" do
    admin = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "mr_admin@test.com", username: "mr_admin", password: "password123", role: admin)
    ShoplineOrder.create!(order_number: "#M1", email: "m@example.com", product_name: "PDRN1", quantity: 1, total_amount: 5000,
                          checkout_amount: 5000, payment_status: "已付款", order_date: Time.utc(Date.current.year, 1, 5, 12))
    get monthly_reports_path
    assert_response :success
    assert_includes response.body, "SL 總表｜歷史紀錄"
    assert_includes response.body, "SL 總表｜新舊客"
    assert_includes response.body, "5,000"
    assert_includes response.body, "三年同期比較"
    assert_includes response.body, "mr-best"
    assert_includes response.body, "付款方式排行"
  end

  test "有分析就顯示在頁首和兩張表下面" do
    admin = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "mr_admin2@test.com", username: "mr_admin2", password: "password123", role: admin)
    ShoplineOrder.create!(order_number: "#M2", email: "m2@example.com", product_name: "PDRN1", quantity: 1, total_amount: 5000,
                          checkout_amount: 5000, payment_status: "已付款", order_date: Time.utc(Date.current.year, 1, 5, 12))
    MonthlyReportNote.create!(report_month: Date.current.beginning_of_month, data_through: Date.current,
                              sections: { "summary" => [{ "title" => "營收靠舊客", "details" => ["舊客 +20%"] }],
                                          "history" => [{ "title" => "客單變高", "details" => [] }],
                                          "new_old" => [{ "title" => "新客變少", "details" => [] }],
                                          "actions" => [{ "title" => "每月一個新客入口", "details" => [] }] })
    get monthly_reports_path
    assert_response :success
    %w[營收靠舊客 舊客\ +20% 客單變高 新客變少 每月一個新客入口 歷史紀錄分析 新舊客分析 建議做法].each do |t|
      assert_includes response.body, t.delete("\\")
    end
  end
end

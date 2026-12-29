# frozen_string_literal: true

require "test_helper"

class MuseCustomerNotesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    sign_in User.create!(email: "mn@test.com", username: "婉鈞", password: "password123", role: role)
    @account = MuseAccount.create!(product_name: "公司 Chloe IG", can_query_members: true)
  end

  def worklog(customers, id: "w-eva")
    MuseRecord.ingest!(@account, { "type" => "工作紀錄", "id" => id, "date" => "2026-12-29", "room" => "CRM-每日升級客人",
                                   "title" => "升級客人", "customers" => customers })
  end

  test "crm_note 記到客人身上（IG 對不到用 email）；重送只更新；已過時不再出現；aespa 查會員讀得到" do
    eva = ShoplineCustomer.create!(full_name: "Eva", email: "Eva@Example.com", membership_level: "白卡")
    mei = ShoplineCustomer.create!(full_name: "小美", email: "mei@example.com", instagram_account: "@xiaomei")
    r = worklog([{ "ig_account" => "evaaa_nobody", "email" => "eva@example.com", "note" => "白卡升級", "crm_note" => "不用 IG，要用官方 LINE 聯絡" },
                 { "ig_account" => "xiaomei", "crm_note" => "喜歡晚上回訊息" },
                 { "ig_account" => "ghost_ig", "crm_note" => "找不到的人" }])

    assert_equal ["不用 IG，要用官方 LINE 聯絡"], MuseCustomerNote.where(shopline_customer_id: eva.id).pluck(:note)
    assert_equal 1, MuseCustomerNote.where(shopline_customer_id: mei.id).count
    assert_nil MuseCustomerNote.find_by(match_key: "ghost_ig").shopline_customer_id

    worklog([{ "ig_account" => "evaaa_nobody", "email" => "eva@example.com", "crm_note" => "不用 IG，用官方 LINE" }])
    assert_equal ["不用 IG，用官方 LINE"], MuseCustomerNote.where(muse_record: r).pluck(:note)

    get customer_path(eva)
    assert_response :success
    assert_includes response.body, "不用 IG，用官方 LINE"
    assert_includes response.body, "CRM-每日升級客人"

    get worklogs_muse_records_path(date: "2026-12-29")
    assert_includes response.body, "Eva"

    note = MuseCustomerNote.find_by!(shopline_customer_id: eva.id)
    post hide_muse_customer_note_path(note)
    assert note.reload.hidden_at
    worklog([{ "ig_account" => "evaaa_nobody", "email" => "eva@example.com", "crm_note" => "不用 IG，用官方 LINE" }])
    get customer_path(eva)
    assert_not_includes response.body, "不用 IG，用官方 LINE"
  end

  test "aespa 查會員會拿回自己記的備註" do
    ShoplineCustomer.create!(full_name: "小美", email: "mei@example.com", instagram_account: "@xiaomei")
    worklog([{ "ig_account" => "xiaomei", "crm_note" => "喜歡晚上回訊息" }], id: "w2")
    get "/muse/members", params: { ig_account: "xiaomei" }, headers: { "Authorization" => "Bearer #{@account.webhook_token}" }
    assert_equal "喜歡晚上回訊息", response.parsed_body.dig("member", "aespa_notes").first["note"]
  end
end

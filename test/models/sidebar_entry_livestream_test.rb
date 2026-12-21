# frozen_string_literal: true

require "test_helper"

class SidebarEntryLivestreamTest < ActiveSupport::TestCase
  def livestream_group
    SidebarEntry.all.find { |g| g[:group_title] == "直播管理" }
  end

  # 2026-12-04 整合：群組只剩一個「直播管理」，4 頁收在它底下
  def livestream_pages(group = livestream_group)
    group[:children].flat_map { |c| c[:children] || [c] }
  end

  test "livestream management group collapses into one entry with 4 pages under it" do
    assert_equal 1, livestream_group[:children].size
    assert_equal 4, livestream_pages.size
  end

  test "new titles and hrefs are present" do
    titles_and_hrefs = livestream_pages.map { |c| [c[:title], c[:href]] }
    assert_includes titles_and_hrefs, ["直播成效總覽", Rails.application.routes.url_helpers.livestream_overview_path]
    assert_includes titles_and_hrefs, ["直播場次", Rails.application.routes.url_helpers.livestreams_path]
    assert_includes titles_and_hrefs, ["產品直播分析", Rails.application.routes.url_helpers.livestream_product_analysis_path]
    assert_includes titles_and_hrefs, ["直播策略", Rails.application.routes.url_helpers.livestream_strategy_path]
  end

  test "old per-product analysis entries are removed from sidebar" do
    titles = livestream_pages.map { |c| c[:title] }
    %w[直播歷史 直播分析\ -\ 全能 直播分析\ -\ 益生菌 直播分析\ -\ 品牌之夜總覽 直播分析\ -\ 薑黃 直播分析\ -\ 代謝錠 直播分析\ -\ 穀胱甘肽 直播策略報表].each do |old_title|
      assert_not_includes titles, old_title
    end
  end

  test "CRM group no longer has a broadcast/直播邀請管理 entry" do
    # 12/4 起 CRM 群組整個拿掉（名單移到名單中心、CRM 效益分析刪除）
    titles = SidebarEntry.all.flat_map { |g| g[:children] }.flat_map { |c| [c] + Array(c[:children]) }.map { |c| c[:title] }
    assert_not_includes titles, "直播邀請管理"
    assert_not_includes titles, "直播戰情室"
    assert_not_includes titles, "CRM 效益分析"
  end

  test "report group collapses into 報告中心 with 6 report pages under it" do
    group = SidebarEntry.all.find { |g| g[:group_title] == "報告" }
    assert_equal 1, group[:children].size
    titles = group[:children].first[:children].map { |c| c[:title] }
    assert_equal %w[報告中心 每日營收儀表板 每週檢討報告 產品報告 新客月報 SEO\ 每日報告], titles
  end

  test "報告中心 shows as a single link (no sub items) for admin" do
    admin_role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    admin = User.create!(email: "sidebar-rc-admin@test.com", username: "sidebar_rc_admin", password: "password123", role: admin_role)
    group = SidebarEntry.visible_for(admin).find { |g| g[:group_title] == "報告" }
    assert_equal ["報告中心"], group[:children].map { |c| c[:title] }
    assert_nil group[:children].first[:children]
  end

  test "SEO-only role sees SEO 每日報告 directly under 報告" do
    role = Role.create!(key: "seo_only_test", name: "SEO only")
    role.page_permissions.create!(controller_name: "seo_reports")
    user = User.create!(email: "sidebar-seo@test.com", username: "sidebar_seo", password: "password123", role: role)
    group = SidebarEntry.visible_for(user).find { |g| g[:group_title] == "報告" }
    assert_equal ["SEO 每日報告"], group[:children].map { |c| c[:title] }
  end

  # ── visible_for：sidebar 過濾邏輯（權限資料本身怎麼來的，由遷移測試專門覆蓋）──

  test "admin sees all 4 livestream entries regardless of page_permissions" do
    admin_role = Role.find_or_create_by!(key: "admin") { |r| r.name = "Admin" }
    admin = User.create!(email: "sidebar-admin@test.com", username: "sidebar_admin", password: "password123", role: admin_role)

    group = SidebarEntry.visible_for(admin).find { |g| g[:group_title] == "直播管理" }
    assert_equal 4, livestream_pages(group).size
  end

  test "role with only livestream_product_analysis permission sees only that one entry" do
    role = Role.create!(key: "sidebar-lpa-#{SecureRandom.hex(4)}", name: "LpaRole")
    PagePermission.create!(role: role, controller_name: "livestream_product_analysis")
    user = User.create!(email: "sidebar-lpa@test.com", username: "sidebar_lpa", password: "password123", role: role)

    group = SidebarEntry.visible_for(user).find { |g| g[:group_title] == "直播管理" }
    assert group, "應該看得到直播管理群組"
    titles = livestream_pages(group).map { |c| c[:title] }
    assert_includes titles, "產品直播分析"
    assert_not_includes titles, "直播成效總覽"
    assert_not_includes titles, "直播場次"
    assert_not_includes titles, "直播策略"
  end

  test "role with no livestream-related permission does not see the group at all" do
    role = Role.create!(key: "sidebar-none-#{SecureRandom.hex(4)}", name: "NoneRole")
    user = User.create!(email: "sidebar-none@test.com", username: "sidebar_none", password: "password123", role: role)

    group = SidebarEntry.visible_for(user).find { |g| g[:group_title] == "直播管理" }
    assert_nil group
  end

  test "rankings and loyal pages are grouped under one entry each (2026-12-04)" do
    group = SidebarEntry.all.find { |g| g[:group_title] == "高消費分析" }
    rankings = group[:children].find { |c| c[:title] == "消費排行榜" }
    assert_equal %w[全期排行 月排行], rankings[:children].map { |c| c[:title] }
    loyal = group[:children].find { |c| c[:title] == "回購常客" }
    assert_equal %w[產品忠實客 產品高破萬次數客人], loyal[:children].map { |c| c[:title] }
    top = group[:children].map { |c| c[:title] }
    assert_not_includes top, "月消費排行榜"
    assert_not_includes top, "產品高破萬次數客人"
  end
end

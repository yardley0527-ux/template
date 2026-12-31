# path: app/models/sidebar_entry.rb
# frozen_string_literal: true

require "cgi"

class SidebarEntry
  class << self
    include Rails.application.routes.url_helpers

    def all(product_key: nil)
      unread_notifications = Notification.unread.count
      [
        {
          group_title: "營運提醒",
          group_icon: "fa-bell",
          children: [
            { href: notification_board_path, title: "營運提醒", icon: "fa-bell",
              subtitle: (unread_notifications.positive? ? unread_notifications.to_s : nil),
              subtitle_class: "badge badge-danger" },
          ]
        },
        # 2026-12-02 名單中心：傳訊名單相關頁面集中成一組，各頁上方有同一排分頁（shared/_list_center_nav）
        {
          group_title: "名單中心",
          group_icon: "fa-envelope-open",
          children: [
            { href: builder_message_lists_path, title: "建名單",         icon: "fa-list-ul" },
            { href: message_lists_path,       title: "已傳名單",         icon: "fa-envelope-open" },
            { href: daily_message_lists_path, title: "每日名單回購成效", icon: "fa-comments" },
            { href: upgraded_members_path,    title: "升級名單",         icon: "fa-arrow-up" },
            { href: stickiness_follow_ups_path,       title: "黏著度分析",     icon: "fa-magnet", children: [
              { href: stickiness_results_path, title: "黏著度成效", icon: "fa-chart-line" },
            ]},
            { href: tracked_customers_path,   title: "營運追蹤名單",     icon: "fa-badge-check" },
            { href: malicious_returns_path,   title: "惡意退貨黑名單",   icon: "fa-user-slash" },
            { href: unpaid_orders_path,       title: "未付款訂單追蹤",   icon: "fa-credit-card-blank" },
          ]
        },
        {
          group_title: "會員管理",
          group_icon: "fa-users",
          children: [
            { href: customers_path,          title: "客人資料庫",     icon: "fa-address-book" },
            { href: product_strategy_path,   title: "首購產品分析",   icon: "fa-chart-line" },
            { href: member_contacts_path,    title: "會員分群",       icon: "fa-address-card" },
            { href: stats_customers_path,    title: "會員卡別統計",   icon: "fa-chart-bar" },
            { href: shopping_credits_path,   title: "購物金分析",     icon: "fa-credit-card" },
            { href: ig_email_lookup_path,    title: "IG 查 Email",    icon: "fa-at" },
            # { href: duplicate_customers_path, title: "重複客戶偵測",  icon: "fa-user-friends" }
          ]
        },
        {
          group_title: "高消費分析",
          group_icon: "fa-gem",
          children: [
            { href: daily_orders_path,               title: "每日訂單明細",   icon: "fa-list-alt", children: [
              { href: message_templates_path, title: "訊息公版", icon: "fa-copy" },
            ]},
            { href: high_spender_first_purchase_path, title: "破萬新客分析",   icon: "fa-gem" },
            { href: crown_members_path,               title: "👑 皇冠會員",    icon: "fa-crown" },
            { href: high_value_orders_path,           title: "破8000訂單速覽", icon: "fa-fire", children: [
              { href: high_value_order_custom_messages_path, title: "客製化訊息", icon: "fa-comment-alt" },
              { href: high_value_follow_ups_path,            title: "待追蹤名單", icon: "fa-clock" },
              { href: high_value_follow_up_results_path,     title: "追蹤成效",   icon: "fa-clipboard-check" },
            ]},
            # 2026-12-04 整合：全期／月排行同一組，上方共用分頁列（shared/_rankings_nav）
            { href: spending_rankings_path, title: "消費排行榜", icon: "fa-trophy-alt", children: [
              { href: spending_rankings_path,         title: "全期排行", icon: "fa-trophy-alt" },
              { href: monthly_spending_rankings_path, title: "月排行",   icon: "fa-calendar-alt" },
            ]},
            # 2026-12-04 整合：產品忠實客＋產品高破萬次數客人，上方共用分頁列（shared/_loyal_nav）
            { href: loyal_customers_path, title: "回購常客", icon: "fa-heart", children: [
              { href: loyal_customers_path,              title: "產品忠實客",         icon: "fa-heart" },
              { href: product_high_value_customers_path, title: "產品高破萬次數客人", icon: "fa-badge" },
            ]},
            { href: black_gold_customers_path,        title: "黑金卡消費備註", icon: "fa-sticky-note" },
          ]
        },
        {
          group_title: "直播管理",
          group_icon: "fa-video",
          children: [
            # 2026-12-04 整合：直播場次為主頁，其他三頁收在底下，各頁上方共用分頁列（shared/_livestream_nav）
            { href: livestreams_path, title: "直播管理", icon: "fa-video", children: [
              { href: livestreams_path,                  title: "直播場次",     icon: "fa-film" },
              { href: livestream_overview_path,          title: "直播成效總覽", icon: "fa-signal" },
              { href: livestream_product_analysis_path,  title: "產品直播分析", icon: "fa-video" },
              { href: livestream_strategy_path,          title: "直播策略",     icon: "fa-chart-line" },
              { href: livestream_scripts_path,           title: "直播訊息模板", icon: "fa-comment-dots" },
            ]},
          ]
        },
        {
          group_title: "產品 & 策略",
          group_icon: "fa-box",
          children: [
            { href: products_path,              title: "年度 Top 產品排行", icon: "fa-trophy" },
            { href: product_inventory_path,     title: "產品庫存",       icon: "fa-boxes" },
            { href: video_topics_path,          title: "產品拍片主題",   icon: "fa-video" },
            { href: muse_accounts_path,         title: "Muse 帳號管理",  icon: "fa-user-circle" },
            { href: muse_records_path,          title: "Muse 資料",      icon: "fa-inbox" },
            { href: performance_muse_records_path, title: "Muse IG 成效", icon: "fa-chart-bar" },
            { href: worklogs_muse_records_path, title: "Chloe × aespa 今日動態", icon: "fa-clipboard-list" },
            { href: muse_sync_channels_path, title: "Muse 同步狀態", icon: "fa-sync" },
            { href: ad_reports_muse_records_path, title: "廣告日報／週報", icon: "fa-ad" },
            { href: ig_muse_records_path,       title: "Muse IG 私訊管理", icon: "fa-comments" },
            { href: muse_notices_path,          title: "Muse 公告",      icon: "fa-bullhorn" },
            { href: ig_insights_path,           title: "IG 官方成效",    icon: "fa-chart-line" },
            { href: ig_broadcasts_path,         title: "限動 +1 一鍵發送", icon: "fa-paper-plane" },
          ]
        },
        {
          group_title: "報告",
          group_icon: "fa-file-alt",
          children: [
            # 2026-12-02 報告整合：每月營運報表、分產品檢討報告併進報告中心分頁，原網址保留
            # 2026-12-04 再整合：其他報告頁收在報告中心底下，各頁上方共用分頁列（shared/_report_center_nav）
            # 2026-12-21 側邊欄不再展開子項目（頁面上方分頁列就能切）：tabs_only 見 visible_for。
            # children 留著給功能使用監控（PageView.sidebar_pages）和沒有報告中心權限的人用。
            { href: order_briefs_path, title: "報告中心", icon: "fa-file-alt", tabs_only: true, children: [
              { href: order_briefs_path,          title: "報告中心",       icon: "fa-file-alt" },
              { href: daily_dashboard_path,       title: "每日營收儀表板", icon: "fa-tachometer-alt" },
              { href: weekly_briefing_path(week_start: "current"), title: "每週檢討報告", icon: "fa-calendar-alt" },
              { href: product_reports_path,       title: "產品報告",       icon: "fa-file-alt" },
              { href: new_customer_reports_path,  title: "新客月報",       icon: "fa-user-plus" },
              { href: seo_reports_path,           title: "SEO 每日報告",   icon: "fa-search" },
            ]},
          ]
        },
        {
          group_title: "社群 & 廣告",
          group_icon: "fa-bullhorn",
          children: [
            { href: live_ad_tests_path,       title: "直播廣告測試",   icon: "fa-bullhorn" },
            { href: ig_audience_path,         title: "IG 受眾重疊分析", icon: "fa-users" },
            { href: ig_followers_path,        title: "IG 粉絲成長追蹤", icon: "fa-chart-line" },
            { href: koc_search_path, title: "業配名單", icon: "fa-star", children: [
                { href: kocs_path,             title: "Hiff 業配名單",     icon: "fa-star" },
                { href: relove_kocs_path,      title: "Relove 業配名單",   icon: "fa-star" },
                { href: body_goals_kocs_path,  title: "Body Goals 業配名單", icon: "fa-star" },
                { href: betterbio_kocs_path,   title: "好好生醫業配名單",   icon: "fa-star" },
                { href: dianbopopo_kocs_path,  title: "Dianbopopo 業配名單", icon: "fa-star" },
                { href: akimia_kocs_path,      title: "微電流面膜業配名單", icon: "fa-star" },
                { href: mirae_kocs_path,       title: "未來美業配名單",     icon: "fa-star" },
                { href: decopop_kocs_path,     title: "大可波波業配名單",   icon: "fa-star" },
                { href: podcast_contacts_path, title: "Podcast 聯絡名單",  icon: "fa-star" },
                { href: kol_contacts_path,     title: "KOL、藝人聯絡名單", icon: "fa-star" },
              ]
            },
            { href: replied_contacts_path, title: "已回覆待追蹤", icon: "fa-reply" },
            # ManyChat 身分比對、來源設定是行銷機會頁的子工具，從那頁的連結進（12/2 起不放側邊欄）
            { href: marketing_opportunities_path, title: "行銷機會", icon: "fa-bullseye" },
          ]
        },
        {
          group_title: "團購",
          group_icon: "fa-handshake",
          children: [
            { href: group_buy_contacts_path, title: "團購合作聯繫", icon: "fa-handshake" },
            { href: group_buy_posts_path, title: "網紅團購商品追蹤", icon: "fa-shopping-bag" },
          ]
        },
        {
          group_title: "Chloe 客服",
          group_icon: "fa-comment",
          children: [
            # 2026-12-07 整合：話術卡、回覆助手、常見問題原本分在三個群組，收成一組，各頁上方共用分頁列（shared/_chloe_nav）
            { href: chloe_replies_path, title: "Chloe 客服", icon: "fa-comment", children: [
              { href: chloe_replies_path,         title: "回覆助手",     icon: "fa-comment" },
              { href: chloe_playbook_path,        title: "Chloe 話術卡", icon: "fa-comments" },
              { href: reply_assistant_index_path, title: "知識庫",       icon: "fa-book" },
              { href: article_faqs_path,          title: "文章問答",     icon: "fa-copy" },
              { href: faqs_path,                  title: "常見問題",     icon: "fa-question-circle" },
              { href: ig_reviews_path,            title: "IG 私訊整理",  icon: "fa-clipboard-list" },
              { href: chloe_reply_logs_path,      title: "詢問紀錄",     icon: "fa-history" },
            ]},
          ]
        },
        {
          group_title: "業配評估",
          group_icon: "fa-star",
          children: [
            { href: kol_candidates_path, title: "業配報價評估", icon: "fa-star" },
          ]
        },
        {
          group_title: "財務",
          group_icon: "fa-file-alt",
          children: [
            { href: koc_contracts_path, title: "合約狀態", icon: "fa-file-alt" },
          ]
        },
        {
          group_title: "工具 & 系統",
          group_icon: "fa-cogs",
          children: [
            { href: monitoring_path,                     title: "功能使用監控",     icon: "fa-chart-line" },
            { href: users_path,                           title: "使用者管理",       icon: "fa-users" },
            { href: imports_path,                         title: "資料匯入",         icon: "fa-upload" },
            { href: line_bot_groups_path,                 title: "LINE 小幫手群組",  icon: "fa-comments" },
          ]
        },
      ]
    end

    # Same shape as .all, but with pages the user's role can't access removed.
    def visible_for(user, product_key: nil)
      entries = all(product_key: product_key)
      allowed = user&.admin? ? nil : (user&.role&.page_permissions&.pluck(:controller_name) || [])

      entries.filter_map do |group|
        children = allowed ? filter_children(group[:children], allowed) : group[:children]
        children = collapse_tabs_only(children, allowed)
        next if children.empty?

        group.merge(children: children)
      end
    end

    private

    # tabs_only 的項目（報告中心）：進得去本頁的人只看到一個連結，子頁靠頁面上方分頁列切換；
    # 進不去本頁的人（例如只有 SEO 報告權限）直接列出他能看的子頁。allowed 為 nil＝管理員。
    def collapse_tabs_only(children, allowed)
      children.flat_map do |child|
        next [child] unless child[:tabs_only]

        controller = PageRegistry.controller_for(child[:href])
        own_allowed = allowed.nil? || controller.nil? || allowed.include?(controller)
        if own_allowed
          [child.except(:children, :tabs_only)]
        else
          Array(child[:children]).reject { |c| c[:href] == child[:href] }
        end
      end
    end

    def filter_children(children, allowed)
      children.filter_map do |child|
        controller = PageRegistry.controller_for(child[:href])

        if child[:children].present?
          # A "#" container (e.g. CRM 效益分析) has no controller of its own, so
          # it must only show up when at least one child is allowed — unlike a
          # real page (e.g. 客人資料庫，或有自己頁面的 業配名單) whose own
          # controller permission should be enough on its own, even with no
          # permitted children.
          own_allowed = controller.present? && allowed.include?(controller)
          sub = filter_children(child[:children], allowed)
          next if sub.empty? && !own_allowed

          child.merge(children: sub)
        else
          child if controller.nil? || allowed.include?(controller)
        end
      end
    end
  end
end

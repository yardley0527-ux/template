Rails.application.routes.draw do
  devise_for :users, skip: [:registrations, :passwords], controllers: { sessions: 'users/sessions' }

  root 'welcome#index'

  resources :message_templates, only: [:index, :create, :update, :destroy] do
    collection { patch :reorder }
  end
  resources :message_template_blocks, only: [:create, :update, :destroy] do
    collection { patch :reorder }
  end
  resources :message_template_images, only: [:create, :destroy]

  resources :faq_categories, only: [:create, :update, :destroy] do
    collection { patch :reorder }
  end
  resources :faqs, only: [:index, :create, :update, :destroy] do
    collection { patch :reorder }
  end
  resources :faq_images, only: [:create, :destroy]

  # 月曆已搬進首頁；舊網址導回首頁（保留 month 參數）
  get "calendar_events", to: redirect(path: "/")
  resources :calendar_events, only: [:new, :create, :edit, :update, :destroy] do
    collection { post :sync_departments }
  end
  resources :bulletin_notes, only: [:create, :destroy] do
    member { patch :toggle }
  end
  # 便條只有 POST；瀏覽器重整/歷史記錄會用 GET 打到這裡，導回首頁而不是 500
  get "/bulletin_notes", to: redirect("/")
  get "/boards/:department", to: "bulletin_notes#board", as: :department_board,
                             constraints: { department: /[^\/]+/ }
  post "/boards/:department/sections", to: "bulletin_notes#create_section", as: :department_board_sections,
                                       constraints: { department: /[^\/]+/ }
  delete "/board_sections/:id", to: "bulletin_notes#destroy_section", as: :board_section

  resources :live_ad_tests, only: [:index, :new, :create, :edit, :update, :destroy]
  resources :marketing_opportunities, only: [:index] do
    collection do
      get :segment
      post :suggest
    end
  end
  resources :manychat_matches, only: [:index] do
    member do
      post :confirm
      post :reject
      post :unlink
    end
  end
  resources :manychat_sources, only: [:index, :new, :create, :edit, :update]
  resources :ig_inbox, only: [:index, :update], controller: "ig_inbox" do
    post :reply, on: :member
    collection do
      post :sync
      post :regenerate_digest
    end
  end
  resources :chloe_replies, only: [:index, :create, :update]
  resources :chloe_reply_logs, only: [:index]
  resources :reply_assistant, only: [:index], controller: "reply_assistant" do
    patch :remove_item, on: :member
  end
  resources :article_faqs, only: [:index]
  resources :ig_reviews, only: [:index]
  resources :group_buy_contacts, only: [:index, :new, :create, :edit, :update, :destroy]

  get  '/group_buy_posts',              to: 'group_buy_posts#index',       as: :group_buy_posts
  post '/group_buy_posts/sync_account', to: 'group_buy_posts#sync_account', as: :sync_account_group_buy_posts
  resources :group_buy_detections, only: [:edit, :update]

  resources :livestreams, only: [:index, :show, :new, :create, :edit, :update, :destroy] do
    resources :livestream_images, only: [:create, :destroy]
    resources :livestream_products, only: [:create, :update, :destroy]
    resources :livestream_gifts, only: [:create, :update, :destroy]
    member do
      post :complete_review
      post :assign_owner
    end
  end
  get '/livestream_overview', to: 'livestream_overview#index', as: :livestream_overview
  get '/livestream_reports', to: 'livestream_reports#index', as: :livestream_reports
  get '/video_topics', to: 'video_topics#index', as: :video_topics
  get '/livestream_scripts', to: 'livestream_scripts#index', as: :livestream_scripts
  get '/crown_members', to: 'crown_members#index', as: :crown_members
  get '/crown_members/rule_preview', to: 'crown_members#rule_preview', as: :crown_rule_preview
  get '/crown_members/log', to: 'crown_members#log', as: :crown_follow_up_log
  post '/crown_members/:customer_id/follow_ups', to: 'crown_members#follow_up', as: :crown_member_follow_ups
  post '/crown_members/:customer_id/line_contact', to: 'crown_members#line_contact', as: :crown_member_line_contact
  get   '/customers/:customer_id/eating_schedule',       to: 'eating_schedules#show',   as: :customer_eating_schedule
  patch '/customers/:customer_id/eating_schedule',       to: 'eating_schedules#update'
  get   '/customers/:customer_id/eating_schedule/print', to: 'eating_schedules#print',  as: :print_customer_eating_schedule
  post  '/customers/:customer_id/eating_schedule/follow_ups', to: 'eating_schedules#follow_up', as: :customer_eating_follow_ups
  post  '/customers/:customer_id/chloe_handoffs', to: 'chloe_handoffs#create', as: :customer_chloe_handoffs
  get '/chloe_playbook', to: 'chloe_playbook#index', as: :chloe_playbook
  get  '/malicious_returns',      to: 'malicious_returns#index', as: :malicious_returns
  post '/malicious_returns/sync', to: 'malicious_returns#sync',  as: :sync_malicious_returns
  get  '/unpaid_orders',               to: 'unpaid_orders#index',   as: :unpaid_orders
  get  '/unpaid_orders/results',       to: 'unpaid_orders#results', as: :results_unpaid_orders
  post '/unpaid_orders/:id/contact',   to: 'unpaid_orders#contact', as: :contact_unpaid_order
  post '/unpaid_orders/:id/give_up',   to: 'unpaid_orders#give_up', as: :give_up_unpaid_order
  post '/unpaid_orders/:id/reopen',    to: 'unpaid_orders#reopen',  as: :reopen_unpaid_order

  get  '/weekly_briefings',                          to: 'weekly_briefings#index',      as: :weekly_briefings
  get  '/weekly_briefings/in_progress',               to: 'weekly_briefings#in_progress', as: :in_progress_weekly_briefing
  get  '/weekly_briefings/:week_start',               to: 'weekly_briefings#show',       as: :weekly_briefing,
                                                       constraints: { week_start: /current|\d{4}-\d{2}-\d{2}/ }
  post '/weekly_briefings/:week_start/regenerate',    to: 'weekly_briefings#regenerate', as: :regenerate_weekly_briefing,
                                                       constraints: { week_start: /current|\d{4}-\d{2}-\d{2}/ }
  get  '/weekly_briefings/:week_start/status',        to: 'weekly_briefings#status',     as: :status_weekly_briefing,
                                                       constraints: { week_start: /current|\d{4}-\d{2}-\d{2}/ }
  post  '/weekly_briefing_todos/:id/preview',         to: 'weekly_briefing_todos#preview',     as: :preview_weekly_briefing_todo
  patch '/weekly_briefing_todos/:id/toggle',          to: 'weekly_briefing_todos#toggle',      as: :toggle_weekly_briefing_todo
  post  '/weekly_briefing_todos/:id/create_task',     to: 'weekly_briefing_todos#create_task', as: :create_task_weekly_briefing_todo
  get '/new_customer_reports', to: 'new_customer_reports#index', as: :new_customer_reports
  get '/livestream_product_analysis',               to: 'livestream_product_analysis#index',         as: :livestream_product_analysis
  get '/livestream_product_analysis/export_missing', to: 'livestream_product_analysis#export_missing', as: :export_missing_livestream_product_analysis
  get '/livestream_product_analysis/export_event',   to: 'livestream_product_analysis#export_event',   as: :export_event_livestream_product_analysis
  get '/livestream_product_analysis/export_action',  to: 'livestream_product_analysis#export_action',  as: :export_action_livestream_product_analysis
  get '/monitoring',          to: 'monitoring#index',           as: :monitoring
  resources :users, only: [:index, :new, :create, :update]
  resources :imports, only: [:index, :create] do
    collection { get :status }
  end
  get  '/high_value_orders',        to: 'high_value_orders#index',    as: :high_value_orders
  get  '/high_value_orders/custom_messages', to: 'high_value_order_custom_messages#index', as: :high_value_order_custom_messages
  get  '/high_value_orders/follow_ups', to: 'high_value_follow_ups#index', as: :high_value_follow_ups
  get  '/high_value_orders/follow_up_results', to: 'high_value_follow_up_results#index', as: :high_value_follow_up_results
  get  '/stickiness',             to: 'stickiness_follow_ups#index',       as: :stickiness_follow_ups
  get  '/stickiness/results',     to: 'stickiness_results#index',          as: :stickiness_results
  post '/stickiness/upsert_note', to: 'stickiness_follow_ups#upsert_note', as: :upsert_stickiness_note
  post '/stickiness/toggle_maintained', to: 'stickiness_follow_ups#toggle_maintained', as: :toggle_stickiness_maintained
  get  '/black_gold_customers',             to: 'black_gold_customers#index',       as: :black_gold_customers
  post '/black_gold_customers/upsert_note', to: 'black_gold_customers#upsert_note', as: :upsert_black_gold_note
  post '/black_gold_customers/analyze',     to: 'black_gold_customers#analyze',     as: :analyze_black_gold_customer
  post '/black_gold_customers/toggle_followed_up', to: 'black_gold_customers#toggle_followed_up', as: :toggle_black_gold_followed_up
  get  '/daily_dashboard',           to: 'daily_dashboard#index',      as: :daily_dashboard
  get  '/daily_orders',             to: 'daily_orders#index',         as: :daily_orders
  get  '/daily_orders/export',      to: 'daily_orders#export',        as: :export_daily_orders
  post '/daily_orders/toggle_customer_flag', to: 'daily_orders#toggle_customer_flag', as: :toggle_daily_orders_customer_flag
  post '/daily_orders/update_customer_type', to: 'daily_orders#update_customer_type', as: :update_daily_orders_customer_type
  post '/daily_orders/mark_eating_asked', to: 'daily_orders#mark_eating_asked', as: :mark_eating_asked_daily_orders
  post '/order_gift_records/upsert', to: 'order_gift_records#upsert',  as: :upsert_order_gift_record
  get  '/member_contacts',                to: 'member_contacts#index',          as: :member_contacts
  get  '/member_contacts/export',        to: 'member_contacts#export',         as: :member_contacts_export
  get  '/member_contacts/expiring',      to: 'member_contacts#expiring',       as: :member_contacts_expiring
  get  '/member_contacts/second_order',  to: 'member_contacts#second_order',   as: :member_contacts_second_order
  post '/member_contacts/refresh_line',  to: 'member_contacts#refresh_line',   as: :member_contacts_refresh_line
  post '/member_contacts/update_sl',     to: 'member_contacts#update_sl',      as: :member_contacts_update_sl
  get  '/ig_dashboard',             to: 'ig_dashboard#index',         as: :ig_dashboard
  get  '/ig_followers',             to: 'ig_followers#index',         as: :ig_followers
  post '/ig_followers/update_now',  to: 'ig_followers#update_now',     as: :update_now_ig_followers
  # KOC 名單（/kocs 與各品牌）共用的公關品寄送紀錄，見 KocGiftShipmentActions
  concern :gift_shippable do
    member do
      post :gift_shipments, action: :create_gift_shipment
      delete 'gift_shipments/:shipment_id', action: :destroy_gift_shipment, as: :gift_shipment
    end
  end
  resources :kocs, only: [:index, :create, :update, :destroy], concerns: :gift_shippable do
    patch :message_template, on: :collection, action: :update_message_template
    patch :toggle_hidden, on: :member
  end
  resources :relove_kocs, only: [:index, :create, :update, :destroy], concerns: :gift_shippable do
    patch :message_template, on: :collection, action: :update_message_template
    patch :toggle_hidden, on: :member
  end
  resources :body_goals_kocs, only: [:index, :create, :update, :destroy], concerns: :gift_shippable do
    patch :message_template, on: :collection, action: :update_message_template
    patch :toggle_hidden, on: :member
  end
  resources :betterbio_kocs, only: [:index, :create, :update, :destroy], concerns: :gift_shippable do
    patch :message_template, on: :collection, action: :update_message_template
    patch :toggle_hidden, on: :member
  end
  resources :dianbopopo_kocs, only: [:index, :create, :update, :destroy], concerns: :gift_shippable do
    patch :message_template, on: :collection, action: :update_message_template
    patch :toggle_hidden, on: :member
  end
  resources :akimia_kocs, only: [:index, :create, :update, :destroy], concerns: :gift_shippable do
    patch :message_template, on: :collection, action: :update_message_template
    patch :toggle_hidden, on: :member
  end
  resources :mirae_kocs, only: [:index, :create, :update, :destroy], concerns: :gift_shippable do
    patch :message_template, on: :collection, action: :update_message_template
    patch :toggle_hidden, on: :member
  end
  resources :decopop_kocs, only: [:index, :create, :update, :destroy], concerns: :gift_shippable do
    patch :message_template, on: :collection, action: :update_message_template
    patch :toggle_hidden, on: :member
  end
  resources :koc_contracts, only: [:index, :update]
  resources :muse_accounts, only: [:index, :create, :update, :destroy] do
    post :regenerate_token, on: :member
    get :queries, on: :collection
  end
  resources :muse_records, only: [:index, :destroy] do
    get :ig, on: :collection
    get :performance, on: :collection
    get :ad_reports, on: :collection
    get :worklogs, on: :collection
    post :worklog_done, on: :member
    post :send_report, on: :collection
  end
  post '/muse/webhook/:token', to: 'muse_webhook#create', as: :muse_webhook
  post '/muse/webhook', to: 'muse_webhook#create'
  get  '/muse/members', to: 'muse_members#show'
  post '/muse/members/query', to: 'muse_members#query'
  get  '/muse/crown_report', to: 'muse_crown_reports#show', as: :muse_crown_report
  get  '/muse/sync_status', to: 'muse_sync_status#show', as: :muse_sync_status
  get  '/muse/ig_insights', to: 'muse_ig_insights#show', as: :muse_ig_insights
  resources :muse_sync_channels, only: [:index, :create, :update, :destroy]
  resources :muse_customer_notes, only: [] do
    post :hide, on: :member
  end
  post '/muse/pr_gifts', to: 'muse_pr_gifts#create'
  get  '/pr_gifts/pending', to: 'pending_pr_gifts#index', as: :pending_pr_gifts
  get  '/muse/notices', to: 'muse_notice_feed#index', as: :muse_notice_feed
  post '/muse/notices/ack', to: 'muse_notice_feed#ack', as: :muse_notice_ack
  resources :muse_notices, only: [:index, :create, :update, :destroy]
  # 限動 +1 一鍵發送（Chloe）
  resources :ig_broadcasts, only: [:index, :create, :show] do
    collection do
      post :refresh
      get :new_template
      post :create_template
      post :upload_template_image
    end
    member do
      post :resume
      post :retry_failed
      post :stop
      get :edit_template
      patch :update_template
      delete :destroy_template
    end
  end
  resources :ig_insights, only: [:index] do
    post :refresh, on: :collection
    post :links, on: :collection
  end
  resources :seo_reports, only: [:index]
  post '/line_bot/webhook', to: 'line_bot#webhook'
  get '/order_briefs', to: 'order_briefs#show', as: :order_briefs
  resources :line_bot_groups, only: [:index, :update] do
    post :preview_order_brief, on: :member
    post :resend_reports, on: :member
  end
  post '/manychat/webhook', to: 'manychat_webhook#create'
  post '/manychat/events', to: 'manychat_webhook#event'
  get  '/koc_search', to: 'koc_search#index', as: :koc_search
  get  '/replied_contacts', to: 'replied_contacts#index', as: :replied_contacts
  resources :podcast_contacts, only: [:index, :create, :update, :destroy] do
    patch :message_template, on: :collection, action: :update_message_template
  end
  resources :kol_contacts, only: [:index, :create, :update, :destroy] do
    patch :message_template, on: :collection, action: :update_message_template
  end
  resources :kol_candidates do
    post :refresh_ig_metrics, on: :member
    resources :kol_metric_snapshots, only: [:create, :destroy]
    resources :kol_buzz_checks, only: [:create, :destroy]
  end
  get  '/ig_audience',              to: 'ig_audience#index',          as: :ig_audience
  get  '/ig_audience/detail',       to: 'ig_audience#detail',         as: :ig_audience_detail
  get  '/ig_audience/export',       to: 'ig_audience#export',         as: :ig_audience_export
  get  '/ig_audience/export_no_line', to: 'ig_audience#export_no_line', as: :ig_audience_export_no_line
  get  '/ig_audience/export_with_line', to: 'ig_audience#export_with_line', as: :ig_audience_export_with_line
  get  '/ig_audience/export_high_value_silent', to: 'ig_audience#export_high_value_silent', as: :ig_audience_export_high_value_silent
  post '/ig_dashboard/refresh',     to: 'ig_dashboard#refresh',       as: :ig_dashboard_refresh
  get "/api/birthday_customers", to: "welcome#birthday_customers"
  # 方案 B PR4：舊直播分析頁併入共用產品分析頁／策略頁「出席與回流」頁籤。
  # 302（非 301）轉址，保留舊網址相容性；舊 controller/view 原封不動保留，
  # 只有這個 index route 被取代（export_* 子路由仍指向舊 controller，未轉址）。
  get '/livestream_analysis', to: redirect(path: "/livestream_strategy/attendance", status: 302), as: :livestream_analysis
  get '/turmeric_analysis',   to: redirect(path: "/livestream_product_analysis?product=turmeric", status: 302), as: :turmeric_analysis
  get '/turmeric_analysis/export_missing', to: 'turmeric_analysis#export_missing',  as: :turmeric_export_missing
  get '/turmeric_analysis/export_event',   to: 'turmeric_analysis#export_event',    as: :turmeric_export_event
  get '/metabolism_analysis', to: redirect(path: "/livestream_product_analysis?product=metabolism", status: 302), as: :metabolism_analysis
  get '/metabolism_analysis/export_missing', to: 'metabolism_analysis#export_missing', as: :metabolism_export_missing
  get '/metabolism_analysis/export_event',   to: 'metabolism_analysis#export_event',   as: :metabolism_export_event
  get '/glutathione_analysis', to: redirect(path: "/livestream_product_analysis?product=glutathione", status: 302), as: :glutathione_analysis
  get '/glutathione_analysis/export_missing', to: 'glutathione_analysis#export_missing',  as: :glutathione_export_missing
  get '/glutathione_analysis/export_event',   to: 'glutathione_analysis#export_event',    as: :glutathione_export_event
  get '/probiotic_analysis', to: redirect(path: "/livestream_product_analysis?product=probiotic", status: 302), as: :probiotic_analysis
  get '/probiotic_analysis/export_missing', to: 'probiotic_analysis#export_missing',  as: :probiotic_export_missing
  get '/probiotic_analysis/export_event',   to: 'probiotic_analysis#export_event',    as: :probiotic_export_event
  get '/probiotic_analysis/export_action',  to: 'probiotic_analysis#export_action',   as: :probiotic_export_action
  get '/omnipotent_analysis', to: redirect(path: "/livestream_product_analysis?product=omnipotent", status: 302), as: :omnipotent_analysis
  get '/omnipotent_analysis/export_missing',    to: 'omnipotent_analysis#export_missing',    as: :omnipotent_export_missing
  get '/omnipotent_analysis/export_event',     to: 'omnipotent_analysis#export_event',      as: :omnipotent_export_event
  get '/omnipotent_analysis/export_whitening', to: 'omnipotent_analysis#export_whitening',  as: :omnipotent_export_whitening
  # CRM 效益分析三頁（ROI／Journey 預測驗證／客服操作分析）2026-12-04 刪除（10/23 起 0 次瀏覽）
  # 直播來源分析已併入直播策略報表的「來源分析」頁籤，舊網址保留轉跳
  get   '/crm/analytics/broadcasts',   to: redirect { |_params, req|
    ["/livestream_strategy/sources", req.query_string.presence].compact.join("?")
  }, as: :crm_broadcasts

  get 'customers/export_inactive',         to: 'customers#export_inactive',         as: :export_inactive_customers
  get 'customers/export_credits_expiring', to: 'customers#export_credits_expiring', as: :export_credits_expiring_customers

  get '/loyal_customers',            to: 'loyal_customers#index',      as: :loyal_customers
  get '/product_high_value_customers', to: 'product_high_value_customers#index', as: :product_high_value_customers
  get '/spending_rankings', to: 'spending_rankings#index', as: :spending_rankings
  get '/monthly_spending_rankings', to: 'monthly_spending_rankings#index', as: :monthly_spending_rankings
  get '/metabolism_qingxian_customers',        to: 'metabolism_qingxian_customers#index',  as: :metabolism_qingxian_customers
  get '/metabolism_qingxian_customers/export', to: 'metabolism_qingxian_customers#export', as: :export_metabolism_qingxian_customers
  get '/message_lists',            to: 'message_lists#index',  as: :message_lists
  get '/message_lists/daily',      to: 'message_lists#daily',  as: :daily_message_lists
  get '/message_lists/builder',    to: 'message_lists#builder', as: :builder_message_lists
  post '/message_lists/builder',   to: 'message_lists#builder_request', as: :builder_request_message_lists
  post '/message_lists/builder/:id/create',    to: 'message_lists#builder_create',    as: :builder_create_message_list
  post '/message_lists/builder/:id/send_back', to: 'message_lists#builder_send_back', as: :builder_send_back_message_list
  post '/message_lists/builder/:id/cancel',    to: 'message_lists#builder_cancel',    as: :builder_cancel_message_list
  get '/message_lists/:id',        to: 'message_lists#show',   as: :message_list
  patch '/message_lists/:id',      to: 'message_lists#update'
  get '/message_lists/:id/export', to: 'message_lists#export', as: :export_message_list
  post '/message_list_recipients/update_field', to: 'message_lists#update_recipient_field', as: :update_message_list_recipient_field
  get '/upgraded_members',           to: 'upgraded_members#index',     as: :upgraded_members
  get  '/duplicate_customers',         to: 'duplicate_customers#index', as: :duplicate_customers
  post '/duplicate_customers/merge',   to: 'duplicate_customers#merge', as: :merge_duplicate_customers
  get '/product_strategy',      to: 'product_strategy#index',      as: :product_strategy
  get '/product_strategy/source/:source', to: 'product_strategy#show', as: :product_strategy_source
  post '/product_strategy/refresh_cohorts', to: 'product_strategy#refresh_cohorts', as: :refresh_product_strategy_cohorts
  get '/product_inventory',     to: 'product_inventory#index',     as: :product_inventory
  get '/product_reports',       to: 'product_reports#index',       as: :product_reports
  get '/subscription_strategy', to: 'subscription_strategy#index', as: :subscription_strategy
  get   '/high_spender_first_purchase',             to: 'high_spender_first_purchase#index',       as: :high_spender_first_purchase
  post  '/high_spender_first_purchase/snapshot',    to: 'high_spender_first_purchase#snapshot',    as: :high_spender_first_purchase_snapshot
  patch '/high_spender_first_purchase/update_field', to: 'high_spender_first_purchase#update_field', as: :high_spender_first_purchase_update_field
  post '/high_spender_follow_ups',              to: 'high_spender_follow_ups#create',        as: :high_spender_follow_ups
  get '/monthly_reports',     to: 'monthly_reports#index',     as: :monthly_reports
  get '/shopping_credits',    to: 'shopping_credits#index',    as: :shopping_credits
  get '/ig_email_lookup',     to: 'ig_email_lookup#index',     as: :ig_email_lookup
  get '/livestream_strategy', to: 'livestream_strategy#index', as: :livestream_strategy
  get '/livestream_strategy/attendance', to: 'livestream_strategy#attendance', as: :livestream_strategy_attendance
  get '/livestream_strategy/sources', to: 'livestream_strategy#sources', as: :livestream_strategy_sources
  get '/livestream_strategy/windows', to: 'livestream_strategy#windows', as: :livestream_strategy_windows

  # ── 營運提醒中心 (Notification Board MVP) ────────────────────────────
  get  '/notification_board',              to: 'notification_board#index',      as: :notification_board
  get  '/notification_board/:id/customers', to: 'notification_board#customers', as: :notification_board_customers
  get  '/notification_board/product_customers', to: 'notification_board#product_customers', as: :notification_board_product_customers
  post '/notification_board/black_overdue_follow_up', to: 'notification_board#black_overdue_follow_up', as: :notification_board_black_overdue_follow_up
  post '/notification_board/:id/mark_read', to: 'notification_board#mark_read', as: :notification_board_mark_read
  post '/notification_board/:id/assign',              to: 'notification_board#assign',              as: :notification_board_assign
  post '/notification_board/:id/start',                to: 'notification_board#start',                as: :notification_board_start
  post '/notification_board/:id/request_verification', to: 'notification_board#request_verification', as: :notification_board_request_verification
  post '/notification_board/:id/snooze',   to: 'notification_board#snooze',   as: :notification_board_snooze
  post '/notification_board/:id/dismiss',   to: 'notification_board#dismiss',   as: :notification_board_dismiss
  post '/notification_board/:id/create_customer_task', to: 'notification_board#create_customer_task', as: :notification_board_create_customer_task

  # ── Product Registry Review UI (Epic B2-0C) ─────────────────────────
  get   '/product_registry',                    to: 'product_registry#index',          as: :product_registry
  patch '/product_registry/products/:id/inventory', to: 'product_registry#update_inventory', as: :product_registry_inventory
  patch '/product_registry/:id/confirm',         to: 'product_registry#confirm',        as: :confirm_product_registry_mapping
  patch '/product_registry/:id/ignore',          to: 'product_registry#ignore',         as: :ignore_product_registry_mapping
  post  '/product_registry/:id/create_product',  to: 'product_registry#create_product', as: :create_product_registry_mapping

  resources :products, only: [:index, :show], param: :id
  resources :customers, only: [:index, :show] do
    collection do
      get :stats
    end
  end
  resources :customers, only: [:index, :show, :edit, :update]do
    collection { get :stats }
    resources :pr_gifts, only: [:create, :update, :destroy] do
      member { patch :confirm }
    end
    resources :albums, only: [:index, :show, :new, :create, :edit, :update, :destroy] do
      resources :photos, only: [:create, :destroy]
    end
  end
  get '/tracked_customers', to: 'tracked_customers#index', as: :tracked_customers


 





































  get 'pages/page_search'

  get 'intel/intel_analytics_dashboard'
  get 'intel/intel_marketing_dashboard'
  get 'intel/intel_privacy'
  get 'intel/intel_build_notes'
  get 'intel/intel_introduction'

  get 'settings/settings_how_it_works'
  get 'settings/settings_layout_options'
  get 'settings/settings_saving_db'
  get 'settings/settings_skin_options'

  get 'info/info_app_docs'
  get 'info/info_app_licensing'
  get 'info/info_app_flavors'
  get 'info/info_app_docs'

  get 'ui/ui_alerts'
  get 'ui/ui_accordion'
  get 'ui/ui_badges'
  get 'ui/ui_breadcrumbs'
  get 'ui/ui_buttons'
  get 'ui/ui_button_group'
  get 'ui/ui_cards'
  get 'ui/ui_carousel'
  get 'ui/ui_collapse'
  get 'ui/ui_dropdowns'
  get 'ui/ui_list_filter'
  get 'ui/ui_modal'
  get 'ui/ui_navbars'
  get 'ui/ui_panels'
  get 'ui/ui_pagination'
  get 'ui/ui_popovers'
  get 'ui/ui_progress_bars'
  get 'ui/ui_scrollspy'
  get 'ui/ui_side_panel'
  get 'ui/ui_spinners'
  get 'ui/ui_tabs_pills'
  get 'ui/ui_toasts'
  get 'ui/ui_tooltips'

  get 'utilities/utilities_borders'
  get 'utilities/utilities_clearfix'
  get 'utilities/utilities_color_pallet'
  get 'utilities/utilities_display_property'
  get 'utilities/utilities_fonts'
  get 'utilities/utilities_flexbox'
  get 'utilities/utilities_helpers'
  get 'utilities/utilities_position'
  get 'utilities/utilities_responsive_grid'
  get 'utilities/utilities_sizing'
  get 'utilities/utilities_spacing'
  get 'utilities/utilities_typography'

  get 'icons/icons_fontawesome_light'
  get 'icons/icons_fontawesome_regular'
  get 'icons/icons_fontawesome_solid'
  get 'icons/icons_fontawesome_brand'

  get 'icons/icons_nextgen_general'
  get 'icons/icons_nextgen_base'

  get 'icons/icons_stack_showcase'
  get 'icons/icons_stack_generate'

  get 'tables/tables_basic'
  get 'tables/tables_generate_style'

  get 'form/form_basic_inputs'
  get 'form/form_checkbox_radio'
  get 'form/form_input_groups'
  get 'form/form_validation'

  get 'plugins/plugin_faq'
  get 'plugins/plugin_waves'
  get 'plugins/plugin_pacejs'
  get 'plugins/plugin_smartpanels'
  get 'plugins/plugin_bootbox'
  get 'plugins/plugin_slimscroll'
  get 'plugins/plugin_throttle'
  get 'plugins/plugin_navigation'
  get 'plugins/plugin_i18next'
  get 'plugins/plugin_appcore'

  get 'datatables/datatables_basic'
  get 'datatables/datatables_autofill'
  get 'datatables/datatables_buttons'
  get 'datatables/datatables_export'
  get 'datatables/datatables_colreorder'
  get 'datatables/datatables_columnfilter'
  get 'datatables/datatables_fixedcolumns'
  get 'datatables/datatables_fixedheader'
  get 'datatables/datatables_keytable'
  get 'datatables/datatables_responsive'
  get 'datatables/datatables_responsive_alt'
  get 'datatables/datatables_rowgroup'
  get 'datatables/datatables_rowreorder'
  get 'datatables/datatables_scroller'
  get 'datatables/datatables_select'
  get 'datatables/datatables_alteditor'

  get 'statistics/statistics_flot'
  get 'statistics/statistics_chartjs'
  get 'statistics/statistics_chartist'
  get 'statistics/statistics_c3'
  get 'statistics/statistics_peity'
  get 'statistics/statistics_sparkline'
  get 'statistics/statistics_easypiechart'
  get 'statistics/statistics_dygraph'

  get 'notifications/notifications_sweetalert2'
  get 'notifications/notifications_toastr'

  get 'form_plugins/form_plugins_colorpicker'
  get 'form_plugins/form_plugins_datepicker'
  get 'form_plugins/form_plugins_daterange_picker'
  get 'form_plugins/form_plugins_dropzone'
  get 'form_plugins/form_plugins_ionrangeslider'
  get 'form_plugins/form_plugins_inputmask'
  get 'form_plugins/form_plugin_imagecropper'
  get 'form_plugins/form_plugin_select2'
  get 'form_plugins/form_plugin_summernote'

  get 'miscellaneous/miscellaneous_fullcalendar'
  get 'miscellaneous/miscellaneous_lightgallery'

  get 'pages/page_chat'
  get 'pages/page_contacts'
  get 'pages/page_faq'
  get 'pages/page_forum_list'
  get 'pages/page_forum_threads'
  get 'pages/page_forum_discussion'
  get 'pages/page_inbox_general'
  get 'pages/page_inbox_read'
  get 'pages/page_inbox_write'
  get 'pages/page_invoice'

  get 'pages/page_forget'
  get 'pages/page_locked'
  get 'pages/page_login'
  get 'pages/page_login_alt'
  get 'pages/page_register'
  get 'pages/page_confirmation'

  get 'pages/page_error'
  get 'pages/page_error_404'
  get 'pages/page_error_announced'
  get 'pages/page_profile'
end

# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.1].define(version: 2027_01_01_160000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_trgm"
  enable_extension "plpgsql"

  create_table "ad_daily_metrics", force: :cascade do |t|
    t.date "day", null: false
    t.string "ad_account_id", null: false
    t.string "campaign_id"
    t.string "campaign_name"
    t.string "adset_name"
    t.string "ad_id", null: false
    t.string "ad_name"
    t.decimal "spend", precision: 12, scale: 2, default: "0.0", null: false
    t.integer "impressions", default: 0, null: false
    t.integer "reach", default: 0, null: false
    t.integer "clicks", default: 0, null: false
    t.integer "link_clicks", default: 0, null: false
    t.jsonb "actions", default: {}, null: false
    t.datetime "fetched_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ad_id", "day"], name: "index_ad_daily_metrics_on_ad_id_and_day", unique: true
    t.index ["day"], name: "index_ad_daily_metrics_on_day"
  end

  create_table "ad_weekly_metrics", force: :cascade do |t|
    t.date "week_end", null: false
    t.integer "spend", default: 0, null: false
    t.integer "ad_follows", default: 0, null: false
    t.jsonb "notes", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["week_end"], name: "index_ad_weekly_metrics_on_week_end", unique: true
  end

  create_table "admins", force: :cascade do |t|
    t.string "email"
    t.string "password_digest"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "akimia_koc_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "akimia_kocs", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "ig_user_id"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.boolean "has_paid_partnership"
    t.integer "post_count"
    t.integer "max_likes"
    t.integer "max_video_views"
    t.datetime "last_post_at"
    t.string "last_post_url"
    t.string "source"
    t.text "notes"
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.string "video_shoot_status", default: "未拍攝", null: false
    t.boolean "email_sent", default: false, null: false
    t.text "logistics_notes"
    t.date "pr_gift_shipped_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hidden", default: false, null: false
    t.index ["ig_username"], name: "index_akimia_kocs_on_ig_username", unique: true
  end

  create_table "albums", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.string "name", null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["shopline_customer_id"], name: "index_albums_on_shopline_customer_id"
  end

  create_table "betterbio_koc_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "betterbio_kocs", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "ig_user_id"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.boolean "has_paid_partnership"
    t.integer "post_count"
    t.integer "max_likes"
    t.integer "max_video_views"
    t.datetime "last_post_at"
    t.string "last_post_url"
    t.string "source"
    t.text "notes"
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.string "video_shoot_status", default: "未拍攝", null: false
    t.boolean "email_sent", default: false, null: false
    t.text "logistics_notes"
    t.date "pr_gift_shipped_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hidden", default: false, null: false
    t.index ["ig_username"], name: "index_betterbio_kocs_on_ig_username", unique: true
  end

  create_table "body_goals_koc_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "body_goals_kocs", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "ig_user_id"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.boolean "has_paid_partnership"
    t.integer "post_count"
    t.integer "max_likes"
    t.integer "max_video_views"
    t.datetime "last_post_at"
    t.string "last_post_url"
    t.string "source"
    t.text "notes"
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.string "video_shoot_status", default: "未拍攝", null: false
    t.boolean "email_sent", default: false, null: false
    t.text "logistics_notes"
    t.date "pr_gift_shipped_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hidden", default: false, null: false
    t.index ["ig_username"], name: "index_body_goals_kocs_on_ig_username", unique: true
  end

  create_table "bulletin_notes", force: :cascade do |t|
    t.text "content", null: false
    t.boolean "done", default: false, null: false
    t.string "created_by"
    t.datetime "done_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "department"
    t.string "section", default: "周待辦", null: false
    t.index ["department", "done", "created_at"], name: "index_bulletin_notes_on_department_and_done_and_created_at"
    t.index ["done", "created_at"], name: "index_bulletin_notes_on_done_and_created_at"
  end

  create_table "bulletin_sections", force: :cascade do |t|
    t.string "department", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["department", "name"], name: "index_bulletin_sections_on_department_and_name", unique: true
  end

  create_table "calendar_events", force: :cascade do |t|
    t.string "title", null: false
    t.string "event_type", default: "other", null: false
    t.date "event_date", null: false
    t.string "time_info"
    t.text "description"
    t.string "departments", default: [], null: false, array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "external_key"
    t.date "end_date"
    t.index ["event_date"], name: "index_calendar_events_on_event_date"
    t.index ["external_key"], name: "index_calendar_events_on_external_key", unique: true
  end

  create_table "chloe_handoffs", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.string "reason", null: false
    t.text "note"
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["shopline_customer_id", "created_at"], name: "index_chloe_handoffs_on_shopline_customer_id_and_created_at"
  end

  create_table "crm_customer_product_cycles", force: :cascade do |t|
    t.string "identity_key", limit: 255, null: false
    t.string "email", limit: 255, null: false
    t.string "product_key", limit: 50, null: false
    t.date "cycle_started_at", null: false
    t.string "source_order_number", limit: 100
    t.integer "bottle_count", null: false
    t.integer "estimated_usage_days", null: false
    t.date "estimated_finish_date", null: false
    t.date "suggested_contact_date", null: false
    t.string "match_status", default: "not_yet_repurchased", null: false
    t.string "matched_next_order_number", limit: 100
    t.date "matched_next_order_date"
    t.string "matched_next_product_key", limit: 50
    t.datetime "matched_at"
    t.integer "manual_override_remaining_days"
    t.date "manual_override_finish_date"
    t.string "manual_override_source", limit: 255
    t.datetime "manual_override_at"
    t.datetime "refreshed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "next_same_product_order_number", limit: 100
    t.date "next_same_product_order_date"
    t.string "follow_up_status"
    t.datetime "last_contacted_at"
    t.date "next_contact_date"
    t.bigint "assigned_to_user_id"
    t.index ["assigned_to_user_id"], name: "index_crm_customer_product_cycles_on_assigned_to_user_id"
    t.index ["follow_up_status"], name: "index_crm_customer_product_cycles_on_follow_up_status"
    t.index ["identity_key", "product_key", "cycle_started_at"], name: "idx_cycles_on_identity_product_cycle", unique: true
    t.index ["match_status"], name: "idx_cycles_on_match_status"
    t.index ["next_contact_date"], name: "index_crm_customer_product_cycles_on_next_contact_date"
    t.index ["product_key", "suggested_contact_date"], name: "idx_cycles_on_product_contact_date"
    t.index ["source_order_number"], name: "idx_cycles_on_source_order_number"
  end

  create_table "crm_customer_product_follow_up_events", force: :cascade do |t|
    t.bigint "cycle_id", null: false
    t.bigint "performed_by_user_id", null: false
    t.string "action", null: false
    t.text "note"
    t.date "next_contact_date"
    t.string "detected_order_number"
    t.datetime "performed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "livestream_id"
    t.index ["cycle_id", "performed_at"], name: "idx_on_cycle_id_performed_at_168647359c"
    t.index ["cycle_id"], name: "index_crm_customer_product_follow_up_events_on_cycle_id"
    t.index ["livestream_id"], name: "index_crm_customer_product_follow_up_events_on_livestream_id"
    t.index ["performed_by_user_id"], name: "idx_on_performed_by_user_id_7d594970a6"
  end

  create_table "crm_customer_product_trackings", force: :cascade do |t|
    t.string "email", limit: 255, null: false
    t.string "product_key", limit: 50, null: false
    t.date "last_order_date", null: false
    t.string "last_order_product_name", limit: 500
    t.integer "last_order_bottles", null: false
    t.date "expected_return_date", null: false
    t.date "suggested_reminder_date", null: false
    t.integer "order_count", default: 0, null: false
    t.integer "total_bottles", default: 0, null: false
    t.datetime "refreshed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "cross_wave_repeat", default: false, null: false
    t.index ["email", "product_key"], name: "idx_crm_tracking_on_email_product", unique: true
    t.index ["product_key", "expected_return_date"], name: "idx_crm_tracking_on_product_return_date"
    t.index ["product_key", "last_order_date"], name: "idx_crm_tracking_on_product_last_order"
  end

  create_table "crm_livestream_outreach_tasks", force: :cascade do |t|
    t.bigint "livestream_id", null: false
    t.bigint "crm_customer_product_cycle_id", null: false
    t.string "identity_key", limit: 255, null: false
    t.bigint "assigned_to_user_id", null: false
    t.date "scheduled_date", null: false
    t.string "status", default: "pending", null: false
    t.string "candidate_reason", limit: 50, null: false
    t.jsonb "hit_summary", default: [], null: false
    t.bigint "created_by_user_id", null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assigned_to_user_id", "scheduled_date", "status"], name: "idx_outreach_tasks_on_assignee_date_status"
    t.index ["livestream_id", "crm_customer_product_cycle_id"], name: "idx_outreach_tasks_on_livestream_cycle", unique: true
    t.index ["livestream_id", "identity_key"], name: "idx_outreach_tasks_on_livestream_identity", unique: true
    t.index ["status"], name: "index_crm_livestream_outreach_tasks_on_status"
  end

  create_table "crm_product_aliases", force: :cascade do |t|
    t.bigint "crm_product_id", null: false
    t.string "alias_name", null: false
    t.string "normalized_alias", null: false
    t.string "status", default: "active", null: false
    t.string "source", default: "seed", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["alias_name"], name: "idx_crm_product_aliases_name"
    t.index ["crm_product_id", "alias_name"], name: "idx_crm_product_aliases_uniq", unique: true
    t.index ["crm_product_id"], name: "index_crm_product_aliases_on_crm_product_id"
    t.index ["status"], name: "idx_crm_product_aliases_status"
  end

  create_table "crm_product_daily_stats", force: :cascade do |t|
    t.string "product_key", limit: 50, null: false
    t.date "stat_date", null: false
    t.integer "not_urgent_count", default: 0, null: false
    t.integer "remind_now_count", default: 0, null: false
    t.integer "overdue_count", default: 0, null: false
    t.integer "at_risk_count", default: 0, null: false
    t.integer "vip_count", default: 0, null: false
    t.integer "big_count", default: 0, null: false
    t.integer "small_count", default: 0, null: false
    t.integer "single_count", default: 0, null: false
    t.datetime "refreshed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_key", "stat_date"], name: "idx_crm_daily_stats_on_product_date", unique: true
    t.index ["stat_date"], name: "idx_crm_daily_stats_on_date"
  end

  create_table "crm_product_monthly_stats", force: :cascade do |t|
    t.string "product_key", limit: 50, null: false
    t.date "stat_month", null: false
    t.integer "new_buyers_count", default: 0, null: false
    t.integer "notified_count", default: 0, null: false
    t.integer "replied_count", default: 0, null: false
    t.integer "ordered_count", default: 0, null: false
    t.decimal "natural_revenue", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "crm_attributed_revenue", precision: 14, scale: 2, default: "0.0", null: false
    t.datetime "refreshed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_key", "stat_month"], name: "idx_crm_monthly_stats_on_product_month", unique: true
    t.index ["stat_month"], name: "idx_crm_monthly_stats_on_month"
  end

  create_table "crm_products", force: :cascade do |t|
    t.string "key", null: false
    t.string "label", null: false
    t.string "status", default: "candidate", null: false
    t.boolean "include_in_analysis", default: false, null: false
    t.string "source"
    t.string "regex_pattern"
    t.string "sql_pattern"
    t.datetime "reviewed_at"
    t.bigint "reviewed_by_user_id"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "availability_status", default: "unknown", null: false
    t.date "expected_restock_date"
    t.date "actual_restock_date"
    t.datetime "inventory_status_updated_at"
    t.bigint "inventory_status_updated_by_id"
    t.text "inventory_note"
    t.index ["availability_status"], name: "index_crm_products_on_availability_status"
    t.index ["key"], name: "index_crm_products_on_key", unique: true
    t.index ["status"], name: "index_crm_products_on_status"
  end

  create_table "crm_repurchase_cycle_configs", force: :cascade do |t|
    t.string "product_key", limit: 50, null: false
    t.integer "bottle_count", null: false
    t.integer "median_days", null: false
    t.integer "sample_size", default: 0, null: false
    t.string "source", default: "manual", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_key", "bottle_count"], name: "idx_cycle_configs_on_product_bottle", unique: true
  end

  create_table "crown_follow_ups", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.bigint "user_id"
    t.string "situation", null: false
    t.text "reply"
    t.text "next_step"
    t.date "next_follow_up_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["next_follow_up_on"], name: "index_crown_follow_ups_on_next_follow_up_on"
    t.index ["shopline_customer_id", "created_at"], name: "index_crown_follow_ups_on_shopline_customer_id_and_created_at"
  end

  create_table "crown_members", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.string "tier"
    t.integer "streak"
    t.date "since_month"
    t.string "best_tier", null: false
    t.string "gold_months", default: [], null: false, array: true
    t.string "diamond_months", default: [], null: false, array: true
    t.integer "gold_longest", default: 0, null: false
    t.integer "diamond_longest", default: 0, null: false
    t.date "gold_last_month"
    t.date "diamond_last_month"
    t.string "missed_months", default: [], null: false, array: true
    t.string "previous_tier"
    t.date "tier_changed_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["shopline_customer_id"], name: "index_crown_members_on_shopline_customer_id", unique: true
    t.index ["tier"], name: "index_crown_members_on_tier"
  end

  create_table "customer_cohort_stats", force: :cascade do |t|
    t.string "identity_key", null: false
    t.string "source", null: false
    t.string "source_family"
    t.date "first_date", null: false
    t.decimal "first_amount", precision: 12, scale: 2, default: "0.0", null: false
    t.text "first_items"
    t.string "level_at_first"
    t.integer "after_days", default: 0, null: false
    t.decimal "after_amount", precision: 12, scale: 2, default: "0.0", null: false
    t.date "first_after_date"
    t.boolean "same_again", default: false, null: false
    t.string "cross_families", default: [], null: false, array: true
    t.jsonb "cross_revenue", default: {}, null: false
    t.date "last_order_date"
    t.text "last_items"
    t.string "level_now"
    t.boolean "upgraded", default: false, null: false
    t.bigint "customer_id"
    t.string "name"
    t.string "instagram_account"
    t.datetime "refreshed_at", null: false
    t.string "second_families", default: [], null: false, array: true
    t.index ["identity_key"], name: "index_customer_cohort_stats_on_identity_key", unique: true
    t.index ["source", "first_date"], name: "index_customer_cohort_stats_on_source_and_first_date"
  end

  create_table "customer_eating_schedules", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.integer "meals_per_day", default: 3, null: false
    t.jsonb "times", default: {}, null: false
    t.boolean "exercise", default: false, null: false
    t.jsonb "items", default: [], null: false
    t.text "note"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "rows", default: [], null: false
    t.text "tips"
    t.index ["shopline_customer_id"], name: "index_customer_eating_schedules_on_shopline_customer_id", unique: true
  end

  create_table "customer_edit_logs", force: :cascade do |t|
    t.bigint "customer_id"
    t.bigint "user_id"
    t.string "customer_name"
    t.string "section"
    t.jsonb "changes_json"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_customer_edit_logs_on_created_at"
    t.index ["customer_id"], name: "index_customer_edit_logs_on_customer_id"
  end

  create_table "customer_merge_logs", force: :cascade do |t|
    t.bigint "orphan_customer_id", null: false
    t.bigint "official_customer_id", null: false
    t.jsonb "orphan_snapshot", default: {}, null: false
    t.integer "reassigned_orders_count", default: 0, null: false
    t.string "merged_by"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["official_customer_id"], name: "index_customer_merge_logs_on_official_customer_id"
    t.index ["orphan_customer_id"], name: "index_customer_merge_logs_on_orphan_customer_id"
  end

  create_table "customer_profiles", force: :cascade do |t|
    t.integer "shopline_customer_id"
    t.boolean "brand_ambassador_training"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "health_profile"
    t.boolean "brand_ambassador_blacklisted"
    t.text "feedback"
    t.text "special_attention"
    t.string "product_tags", default: [], null: false, array: true
    t.string "health_tags", default: [], null: false, array: true
    t.datetime "renewal_confirmed_at"
    t.date "renewal_confirmed_for"
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "invited_to_follow_product_ig", default: false, null: false
    t.string "shengting_product_tags", default: [], null: false, array: true
    t.boolean "health_inquiry_declined", default: false, null: false
    t.string "customer_type"
    t.text "stickiness_note"
    t.datetime "stickiness_followed_up_at"
    t.string "stickiness_note_edited_by"
    t.boolean "stickiness_maintained", default: false, null: false
    t.boolean "recipe_message_sent", default: false, null: false
    t.text "black_gold_note"
    t.string "black_gold_note_edited_by"
    t.jsonb "black_gold_ai_watch", default: [], null: false
    t.jsonb "black_gold_ai_next_actions", default: [], null: false
    t.datetime "black_gold_ai_generated_at"
    t.date "black_gold_ai_for_order_date"
    t.boolean "black_gold_followed_up", default: false, null: false
    t.boolean "skip_follow_up", default: false, null: false
    t.boolean "blacklisted", default: false, null: false
    t.boolean "churned", default: false, null: false
    t.string "churned_products", default: [], null: false, array: true
    t.string "tracked_products", default: [], null: false, array: true
    t.string "negative_tags", default: [], null: false, array: true
    t.datetime "notes_updated_at"
    t.boolean "tracked", default: false, null: false
    t.datetime "eating_asked_at"
    t.boolean "contact_via_line", default: false, null: false
    t.index ["health_tags"], name: "index_customer_profiles_on_health_tags", using: :gin
    t.index ["product_tags"], name: "index_customer_profiles_on_product_tags", using: :gin
    t.index ["shopline_customer_id"], name: "index_customer_profiles_on_shopline_customer_id"
  end

  create_table "customer_purchase_summaries", force: :cascade do |t|
    t.string "email", null: false
    t.string "first_product"
    t.string "first_series"
    t.datetime "first_date"
    t.decimal "first_amount", precision: 12, scale: 2
    t.integer "purchase_count", default: 1, null: false
    t.boolean "silent_only", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "first_order_number"
    t.string "second_order_number"
    t.string "second_product"
    t.string "second_series"
    t.datetime "second_date"
    t.datetime "last_order_date"
    t.integer "silent_days_threshold", default: 30, null: false
    t.string "mobile_phone"
    t.string "identity_key", null: false
    t.date "follow_up_week"
    t.boolean "line_bound", default: false, null: false
    t.string "follow_up_product"
    t.integer "first_bottles"
    t.index ["email"], name: "index_customer_purchase_summaries_on_email"
    t.index "lower(TRIM(BOTH FROM email))", name: "index_cps_on_lower_trim_email"
    t.index ["first_amount", "first_date"], name: "index_cps_on_first_amount_and_first_date"
    t.index ["first_amount"], name: "index_cps_on_first_amount"
    t.index ["first_date"], name: "index_customer_purchase_summaries_on_first_date"
    t.index ["first_order_number"], name: "index_customer_purchase_summaries_on_first_order_number"
    t.index ["first_series"], name: "index_customer_purchase_summaries_on_first_series"
    t.index ["identity_key"], name: "index_customer_purchase_summaries_on_identity_key", unique: true
    t.index ["last_order_date"], name: "index_customer_purchase_summaries_on_last_order_date"
    t.index ["mobile_phone"], name: "index_customer_purchase_summaries_on_mobile_phone"
    t.index ["purchase_count"], name: "index_customer_purchase_summaries_on_purchase_count"
    t.index ["second_series"], name: "index_customer_purchase_summaries_on_second_series"
    t.index ["silent_only"], name: "index_customer_purchase_summaries_on_silent_only"
  end

  create_table "customer_series_loyalties", force: :cascade do |t|
    t.string "email", null: false
    t.string "series", null: false
    t.integer "order_count", default: 0, null: false
    t.decimal "total_amount", precision: 10, scale: 2, default: "0.0"
    t.date "first_date"
    t.date "last_date"
    t.integer "days_since_last"
    t.string "tier"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "first_half_avg_amount", precision: 10, scale: 2
    t.decimal "second_half_avg_amount", precision: 10, scale: 2
    t.decimal "growth_rate_pct", precision: 6, scale: 1
    t.boolean "is_growing", default: false, null: false
    t.index ["email", "series"], name: "index_customer_series_loyalties_on_email_and_series", unique: true
    t.index ["is_growing"], name: "index_customer_series_loyalties_on_is_growing"
    t.index ["series"], name: "index_customer_series_loyalties_on_series"
    t.index ["tier"], name: "index_customer_series_loyalties_on_tier"
  end

  create_table "daily_briefings", force: :cascade do |t|
    t.date "briefing_date", null: false
    t.string "status", default: "pending", null: false
    t.jsonb "summary", default: [], null: false
    t.jsonb "dropped_balls", default: [], null: false
    t.jsonb "pending_decisions", default: [], null: false
    t.text "error_message"
    t.datetime "generated_at"
    t.jsonb "meta", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["briefing_date"], name: "index_daily_briefings_on_briefing_date", unique: true
  end

  create_table "daily_member_stats", force: :cascade do |t|
    t.date "stat_date", null: false
    t.integer "line_friends", comment: "targetedReaches 好友數"
    t.integer "line_followers", comment: "曾加入好友總計"
    t.integer "line_blocks", comment: "封鎖數"
    t.integer "sl_total_members"
    t.integer "sl_purchased_members"
    t.integer "line_bound_members", comment: "行動會員卡綁定人數"
    t.integer "line_and_sl_members", comment: "官方好友+是網站會員"
    t.integer "unbound_purchased", comment: "手機未綁定但已消費"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "api_push"
    t.integer "api_reply"
    t.index ["stat_date"], name: "index_daily_member_stats_on_stat_date", unique: true
  end

  create_table "dandy_inventory_snapshots", force: :cascade do |t|
    t.date "snapshot_date", null: false
    t.datetime "synced_at", null: false
    t.date "latest_entry_date"
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["snapshot_date"], name: "index_dandy_inventory_snapshots_on_snapshot_date", unique: true
  end

  create_table "decopop_koc_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "decopop_kocs", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "ig_user_id"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.boolean "has_paid_partnership"
    t.integer "post_count"
    t.integer "max_likes"
    t.integer "max_video_views"
    t.datetime "last_post_at"
    t.string "last_post_url"
    t.string "source"
    t.text "notes"
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.string "video_shoot_status", default: "未拍攝", null: false
    t.boolean "email_sent", default: false, null: false
    t.text "logistics_notes"
    t.date "pr_gift_shipped_at"
    t.boolean "hidden", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ig_username"], name: "index_decopop_kocs_on_ig_username", unique: true
  end

  create_table "department_updates", force: :cascade do |t|
    t.string "department", null: false
    t.date "log_date", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["department", "log_date"], name: "index_department_updates_on_department_and_log_date", unique: true
    t.index ["log_date"], name: "index_department_updates_on_log_date"
  end

  create_table "dianbopopo_koc_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "dianbopopo_kocs", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "ig_user_id"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.boolean "has_paid_partnership"
    t.integer "post_count"
    t.integer "max_likes"
    t.integer "max_video_views"
    t.datetime "last_post_at"
    t.string "last_post_url"
    t.string "source"
    t.text "notes"
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.string "video_shoot_status", default: "未拍攝", null: false
    t.boolean "email_sent", default: false, null: false
    t.text "logistics_notes"
    t.date "pr_gift_shipped_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hidden", default: false, null: false
    t.index ["ig_username"], name: "index_dianbopopo_kocs_on_ig_username", unique: true
  end

  create_table "eating_follow_ups", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.string "product_key", null: false
    t.text "usage_note"
    t.text "next_step"
    t.date "next_on"
    t.text "gift_note"
    t.string "restock_status"
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["next_on"], name: "index_eating_follow_ups_on_next_on"
    t.index ["shopline_customer_id", "product_key", "created_at"], name: "index_eating_follow_ups_on_customer_product"
  end

  create_table "faq_categories", force: :cascade do |t|
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "faq_images", force: :cascade do |t|
    t.bigint "faq_id", null: false
    t.string "cloudinary_public_id", null: false
    t.string "url", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["faq_id"], name: "index_faq_images_on_faq_id"
  end

  create_table "faqs", force: :cascade do |t|
    t.bigint "faq_category_id", null: false
    t.text "question", null: false
    t.text "answer"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["faq_category_id", "position"], name: "index_faqs_on_faq_category_id_and_position"
    t.index ["faq_category_id"], name: "index_faqs_on_faq_category_id"
  end

  create_table "group_buy_contacts", force: :cascade do |t|
    t.string "brand_name", null: false
    t.string "product"
    t.string "channel"
    t.string "contact_handle"
    t.date "contacted_on"
    t.string "status", default: "待回覆", null: false
    t.date "follow_up_on"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["contacted_on"], name: "index_group_buy_contacts_on_contacted_on"
    t.index ["status"], name: "index_group_buy_contacts_on_status"
  end

  create_table "group_buy_detections", force: :cascade do |t|
    t.bigint "ig_post_id", null: false
    t.boolean "is_group_buy", default: false, null: false
    t.integer "confidence", default: 0, null: false
    t.text "matched_keywords", default: [], null: false, array: true
    t.string "detected_brand"
    t.string "detected_product_name"
    t.string "status", default: "待確認", null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ig_post_id"], name: "index_group_buy_detections_on_ig_post_id", unique: true
    t.index ["status"], name: "index_group_buy_detections_on_status"
  end

  create_table "health_assessment_products", force: :cascade do |t|
    t.bigint "shopline_customer_health_assessment_id", null: false
    t.bigint "product_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id"], name: "index_health_assessment_products_on_product_id"
    t.index ["shopline_customer_health_assessment_id"], name: "idx_on_shopline_customer_health_assessment_id_6907628e29"
  end

  create_table "high_spender_follow_ups", force: :cascade do |t|
    t.string "identity_key", null: false
    t.text "note", null: false
    t.datetime "followed_up_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["identity_key"], name: "index_high_spender_follow_ups_on_identity_key"
  end

  create_table "ig_broadcast_recipients", force: :cascade do |t|
    t.bigint "ig_broadcast_id", null: false
    t.bigint "ig_conversation_id"
    t.string "igsid", null: false
    t.string "username"
    t.string "trigger_text"
    t.datetime "trigger_at"
    t.string "status", default: "pending", null: false
    t.string "error"
    t.datetime "sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ig_broadcast_id", "igsid"], name: "index_ig_broadcast_recipients_on_ig_broadcast_id_and_igsid", unique: true
    t.index ["ig_broadcast_id"], name: "index_ig_broadcast_recipients_on_ig_broadcast_id"
    t.index ["ig_conversation_id"], name: "index_ig_broadcast_recipients_on_ig_conversation_id"
    t.index ["igsid", "status"], name: "index_ig_broadcast_recipients_on_igsid_and_status"
  end

  create_table "ig_broadcast_templates", force: :cascade do |t|
    t.string "account_key", null: false
    t.string "name", null: false
    t.jsonb "parts", default: [], null: false
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "keyword"
    t.boolean "story_only", default: true, null: false
    t.index ["user_id"], name: "index_ig_broadcast_templates_on_user_id"
  end

  create_table "ig_broadcasts", force: :cascade do |t|
    t.string "account_key", null: false
    t.bigint "ig_broadcast_template_id"
    t.string "template_name", null: false
    t.jsonb "parts", default: [], null: false
    t.string "keyword"
    t.string "status", default: "sending", null: false
    t.bigint "created_by_id"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_ig_broadcasts_on_created_by_id"
    t.index ["ig_broadcast_template_id"], name: "index_ig_broadcasts_on_ig_broadcast_template_id"
  end

  create_table "ig_conversations", force: :cascade do |t|
    t.string "account_key", null: false
    t.string "conversation_id", null: false
    t.string "customer_igsid", null: false
    t.string "customer_username"
    t.datetime "last_message_at"
    t.boolean "awaiting_reply", default: false, null: false
    t.datetime "last_customer_message_at"
    t.string "status", default: "open", null: false
    t.string "category"
    t.boolean "sensitive", default: false, null: false
    t.string "sensitive_reason"
    t.datetime "classified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_key", "conversation_id"], name: "index_ig_conversations_on_account_key_and_conversation_id", unique: true
    t.index ["awaiting_reply", "last_customer_message_at"], name: "idx_on_awaiting_reply_last_customer_message_at_1b804402a4"
  end

  create_table "ig_follower_snapshots", force: :cascade do |t|
    t.string "account", null: false
    t.date "snapshot_date", null: false
    t.integer "followers", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account", "snapshot_date"], name: "index_ig_follower_snapshots_on_account_and_snapshot_date", unique: true
  end

  create_table "ig_inbox_digests", force: :cascade do |t|
    t.date "day", null: false
    t.string "status", default: "pending", null: false
    t.text "overview"
    t.jsonb "suggestions", default: [], null: false
    t.text "error_message"
    t.datetime "generated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["day"], name: "index_ig_inbox_digests_on_day", unique: true
  end

  create_table "ig_insight_points", force: :cascade do |t|
    t.string "account_key", null: false
    t.string "kind", null: false
    t.string "external_id", null: false
    t.datetime "posted_at"
    t.datetime "captured_at", null: false
    t.jsonb "metrics", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_key", "external_id", "captured_at"], name: "idx_ig_insight_points_media_time"
  end

  create_table "ig_insight_snapshots", force: :cascade do |t|
    t.string "account_key", null: false
    t.string "kind", null: false
    t.string "external_id", null: false
    t.date "day", null: false
    t.datetime "posted_at"
    t.string "media_type"
    t.string "permalink"
    t.text "caption"
    t.jsonb "metrics", default: {}, null: false
    t.datetime "fetched_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "image_url"
    t.index ["account_key", "kind", "day"], name: "index_ig_insight_snapshots_on_account_key_and_kind_and_day"
    t.index ["account_key", "kind", "external_id"], name: "idx_ig_insight_snapshots_unique", unique: true
  end

  create_table "ig_messages", force: :cascade do |t|
    t.bigint "ig_conversation_id", null: false
    t.string "message_id", null: false
    t.boolean "from_customer", null: false
    t.text "text"
    t.datetime "sent_at", null: false
    t.bigint "sent_by_user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "story_reply", default: false, null: false
    t.string "story_id"
    t.string "media_kind"
    t.text "media_url"
    t.text "media_link"
    t.index ["ig_conversation_id", "sent_at"], name: "index_ig_messages_on_ig_conversation_id_and_sent_at"
    t.index ["ig_conversation_id"], name: "index_ig_messages_on_ig_conversation_id"
    t.index ["message_id"], name: "index_ig_messages_on_message_id", unique: true
    t.index ["sent_by_user_id"], name: "index_ig_messages_on_sent_by_user_id"
  end

  create_table "ig_order_sources", force: :cascade do |t|
    t.string "order_number", null: false
    t.string "ga_source"
    t.string "ga_medium"
    t.string "ga_campaign"
    t.string "ga_content"
    t.decimal "ga_revenue", precision: 12, scale: 2
    t.integer "ga_rows", default: 1, null: false
    t.string "level", null: false
    t.string "account_key"
    t.date "day"
    t.integer "card_index"
    t.datetime "fetched_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_key", "day"], name: "index_ig_order_sources_on_account_key_and_day"
    t.index ["order_number"], name: "index_ig_order_sources_on_order_number", unique: true
  end

  create_table "ig_posts", force: :cascade do |t|
    t.bigint "ig_profile_id", null: false
    t.string "shortcode", null: false
    t.text "caption"
    t.integer "likes", default: 0
    t.integer "comments", default: 0
    t.datetime "posted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "url"
    t.text "hashtags", default: [], null: false, array: true
    t.text "mentions", default: [], null: false, array: true
    t.text "tagged_users", default: [], null: false, array: true
    t.string "product_type"
    t.index ["ig_profile_id"], name: "index_ig_posts_on_ig_profile_id"
    t.index ["shortcode"], name: "index_ig_posts_on_shortcode", unique: true
  end

  create_table "ig_profiles", force: :cascade do |t|
    t.string "username", null: false
    t.string "display_name"
    t.text "bio"
    t.integer "follower_count", default: 0
    t.integer "following_count", default: 0
    t.integer "post_count", default: 0
    t.string "profile_pic_url"
    t.string "external_url"
    t.boolean "is_verified", default: false
    t.datetime "last_scraped_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["username"], name: "index_ig_profiles_on_username", unique: true
  end

  create_table "ig_review_items", force: :cascade do |t|
    t.string "source_key", null: false
    t.string "kind", null: false
    t.string "severity"
    t.text "title", null: false
    t.jsonb "detail", default: {}, null: false
    t.string "event_codes", default: [], null: false, array: true
    t.string "customer_name"
    t.string "customer_email"
    t.date "as_of"
    t.string "status", default: "open", null: false
    t.text "note"
    t.bigint "handled_by_user_id"
    t.datetime "handled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind", "status"], name: "index_ig_review_items_on_kind_and_status"
    t.index ["source_key"], name: "index_ig_review_items_on_source_key", unique: true
  end

  create_table "ig_snapshots", force: :cascade do |t|
    t.bigint "ig_profile_id", null: false
    t.integer "follower_count", default: 0
    t.integer "post_count", default: 0
    t.date "snapshot_date", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ig_profile_id", "snapshot_date"], name: "index_ig_snapshots_on_ig_profile_id_and_snapshot_date", unique: true
    t.index ["ig_profile_id"], name: "index_ig_snapshots_on_ig_profile_id"
  end

  create_table "ig_story_links", force: :cascade do |t|
    t.string "account_key", null: false
    t.date "day", null: false
    t.integer "card_index"
    t.string "target_url", null: false
    t.string "utm_campaign", null: false
    t.string "utm_content", null: false
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_key", "day", "card_index"], name: "index_ig_story_links_on_account_key_and_day_and_card_index", unique: true
    t.index ["user_id"], name: "index_ig_story_links_on_user_id"
  end

  create_table "import_runs", force: :cascade do |t|
    t.string "kind", null: false
    t.string "file_name", null: false
    t.string "file_checksum", null: false
    t.jsonb "meta", default: {}, null: false
    t.integer "processed_rows", default: 0, null: false
    t.integer "upserted_rows", default: 0, null: false
    t.integer "skipped_rows", default: 0, null: false
    t.integer "error_rows", default: 0, null: false
    t.jsonb "error_messages", default: [], null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind", "file_checksum"], name: "index_import_runs_on_kind_and_file_checksum"
  end

  create_table "koc_gift_shipments", force: :cascade do |t|
    t.date "shipped_on", null: false
    t.string "items"
    t.text "notes"
    t.bigint "created_by_user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "recipient_type", null: false
    t.bigint "recipient_id", null: false
    t.index ["recipient_type", "recipient_id", "shipped_on"], name: "index_koc_gift_shipments_on_recipient"
  end

  create_table "koc_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "kocs", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "ig_user_id"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.boolean "has_paid_partnership"
    t.integer "post_count"
    t.integer "max_likes"
    t.integer "max_video_views"
    t.datetime "last_post_at"
    t.string "last_post_url"
    t.string "source"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "max_video_views_url"
    t.string "video_shoot_status", default: "未拍攝", null: false
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.boolean "email_sent", default: false, null: false
    t.date "pr_gift_shipped_at"
    t.text "logistics_notes"
    t.boolean "hidden", default: false, null: false
    t.date "contract_sent_at"
    t.date "contract_received_at"
    t.date "video_posted_at"
    t.date "ad_start_at"
    t.date "ad_end_at"
    t.date "paid_at"
    t.index ["ig_username"], name: "index_kocs_on_ig_username", unique: true
  end

  create_table "kol_buzz_checks", force: :cascade do |t|
    t.bigint "kol_candidate_id", null: false
    t.string "source", default: "web", null: false
    t.text "summary", null: false
    t.string "sentiment", default: "unknown", null: false
    t.string "checked_by", default: "claude_websearch", null: false
    t.datetime "checked_at", null: false
    t.jsonb "raw_links", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kol_candidate_id"], name: "index_kol_buzz_checks_on_kol_candidate_id"
  end

  create_table "kol_candidates", force: :cascade do |t|
    t.string "name", null: false
    t.string "campaign"
    t.string "status", default: "待接洽", null: false
    t.string "instagram_handle"
    t.string "tiktok_handle"
    t.string "youtube_handle"
    t.text "bio"
    t.string "content_tags"
    t.string "contact_email"
    t.string "contact_line_id"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "ai_analysis"
    t.datetime "ai_analysis_updated_at"
    t.index ["status"], name: "index_kol_candidates_on_status"
  end

  create_table "kol_contacts", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.text "notes"
    t.string "source"
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.boolean "email_sent", default: false, null: false
    t.text "logistics_notes"
    t.date "pr_gift_shipped_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ig_username"], name: "index_kol_contacts_on_ig_username", unique: true
  end

  create_table "kol_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "kol_metric_snapshots", force: :cascade do |t|
    t.bigint "kol_candidate_id", null: false
    t.string "platform", null: false
    t.integer "followers_count"
    t.integer "following_count"
    t.integer "posts_count"
    t.decimal "engagement_rate", precision: 6, scale: 3
    t.integer "avg_views"
    t.integer "avg_likes"
    t.string "source", default: "manual", null: false
    t.datetime "fetched_at", null: false
    t.jsonb "raw_data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kol_candidate_id"], name: "index_kol_metric_snapshots_on_kol_candidate_id"
  end

  create_table "kol_quote_items", force: :cascade do |t|
    t.bigint "kol_candidate_id", null: false
    t.string "item_name", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.boolean "tax_included", default: false, null: false
    t.string "period"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kol_candidate_id"], name: "index_kol_quote_items_on_kol_candidate_id"
  end

  create_table "korean_brand_leads", force: :cascade do |t|
    t.string "product_name", null: false
    t.string "source_url"
    t.string "contact_channel"
    t.date "contacted_at"
    t.text "email_content"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "follow_up"
    t.string "status", default: "待聯絡", null: false
  end

  create_table "line_bot_groups", force: :cascade do |t|
    t.string "group_id", null: false
    t.string "name"
    t.boolean "active", default: true, null: false
    t.datetime "joined_at"
    t.datetime "left_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "subscriptions", default: [], null: false, array: true
    t.index ["group_id"], name: "index_line_bot_groups_on_group_id", unique: true
  end

  create_table "line_broadcast_highlights", force: :cascade do |t|
    t.datetime "push_time"
    t.string "topic"
    t.string "image_url", null: false
    t.string "cloudinary_public_id", null: false
    t.text "note"
    t.decimal "revenue"
    t.decimal "read_rate"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "line_digest_deliveries", force: :cascade do |t|
    t.string "topic", null: false
    t.date "report_date", null: false
    t.integer "group_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["topic", "report_date"], name: "index_line_digest_deliveries_on_topic_and_report_date", unique: true
  end

  create_table "list_requests", force: :cascade do |t|
    t.bigint "user_id"
    t.text "description", null: false
    t.date "sent_on", null: false
    t.string "target_product", null: false
    t.string "status", default: "pending", null: false
    t.text "feedback"
    t.text "summary"
    t.jsonb "emails", default: [], null: false
    t.jsonb "segments", default: {}, null: false
    t.text "error"
    t.bigint "message_list_id"
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_list_id"], name: "index_list_requests_on_message_list_id"
    t.index ["status"], name: "index_list_requests_on_status"
    t.index ["user_id"], name: "index_list_requests_on_user_id"
  end

  create_table "live_ad_tests", force: :cascade do |t|
    t.date "date", null: false
    t.string "platform"
    t.string "product"
    t.string "link_keyword"
    t.string "start_time"
    t.string "end_time"
    t.boolean "ran_ads", default: false, null: false
    t.string "ad_approved_time"
    t.decimal "ad_spend", precision: 12, scale: 2, default: "0.0", null: false
    t.integer "viewers_entry"
    t.integer "viewers_peak"
    t.integer "viewers_end"
    t.integer "orders", default: 0, null: false
    t.decimal "revenue", precision: 12, scale: 2, default: "0.0", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["date"], name: "index_live_ad_tests_on_date"
    t.index ["platform"], name: "index_live_ad_tests_on_platform"
  end

  create_table "live_events", id: :serial, force: :cascade do |t|
    t.date "event_date", null: false
    t.integer "year", null: false
    t.integer "month", null: false
    t.string "event_name", limit: 100, null: false
    t.text "featured_products"
    t.integer "order_count"
    t.decimal "revenue", precision: 12
    t.text "notes"
    t.datetime "created_at", precision: nil, default: -> { "now()" }
    t.datetime "updated_at", precision: nil, default: -> { "now()" }
  end

  create_table "livestream_gifts", force: :cascade do |t|
    t.bigint "livestream_id", null: false
    t.string "description", null: false
    t.boolean "highlight", default: false, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["livestream_id"], name: "index_livestream_gifts_on_livestream_id"
  end

  create_table "livestream_images", force: :cascade do |t|
    t.bigint "livestream_id", null: false
    t.string "cloudinary_public_id", null: false
    t.string "url", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["livestream_id"], name: "index_livestream_images_on_livestream_id"
  end

  create_table "livestream_products", force: :cascade do |t|
    t.bigint "livestream_id", null: false
    t.string "name", null: false
    t.integer "price", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["livestream_id"], name: "index_livestream_products_on_livestream_id"
  end

  create_table "livestreams", force: :cascade do |t|
    t.date "date", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "analysis_note"
    t.string "product_keys", default: [], null: false, array: true
    t.integer "total_orders", default: 0, null: false
    t.decimal "total_revenue", precision: 14, scale: 2, default: "0.0", null: false
    t.integer "level_black_count", default: 0, null: false
    t.decimal "level_black_amount", precision: 14, scale: 2, default: "0.0", null: false
    t.integer "level_gold_count", default: 0, null: false
    t.decimal "level_gold_amount", precision: 14, scale: 2, default: "0.0", null: false
    t.integer "level_silver_count", default: 0, null: false
    t.decimal "level_silver_amount", precision: 14, scale: 2, default: "0.0", null: false
    t.integer "level_white_count", default: 0, null: false
    t.decimal "level_white_amount", precision: 14, scale: 2, default: "0.0", null: false
    t.integer "level_normal_count", default: 0, null: false
    t.decimal "level_normal_amount", precision: 14, scale: 2, default: "0.0", null: false
    t.string "title"
    t.integer "reported_orders"
    t.decimal "reported_revenue", precision: 14, scale: 2
    t.integer "window_days", default: 3, null: false
    t.integer "total_buyers", default: 0, null: false
    t.integer "new_buyers", default: 0, null: false
    t.datetime "stats_refreshed_at"
    t.bigint "owner_user_id"
    t.datetime "review_completed_at"
    t.bigint "review_completed_by_user_id"
    t.index ["date"], name: "index_livestreams_on_date", unique: true
    t.index ["owner_user_id"], name: "index_livestreams_on_owner_user_id"
    t.index ["product_keys"], name: "index_livestreams_on_product_keys", using: :gin
  end

  create_table "manychat_checks", force: :cascade do |t|
    t.date "date", null: false
    t.string "account_key", null: false
    t.string "time_slot", null: false
    t.boolean "checked", default: false, null: false
    t.bigint "checked_by_user_id"
    t.datetime "checked_at"
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["checked_by_user_id"], name: "index_manychat_checks_on_checked_by_user_id"
    t.index ["date", "account_key", "time_slot"], name: "index_manychat_checks_on_date_account_slot", unique: true
  end

  create_table "manychat_events", force: :cascade do |t|
    t.string "account_key", null: false
    t.bigint "subscriber_id", null: false
    t.bigint "manychat_subscriber_id"
    t.string "event_id", null: false
    t.string "event_type", null: false
    t.string "source_key"
    t.string "campaign_key"
    t.string "flow_ns"
    t.string "flow_version"
    t.jsonb "properties", default: {}, null: false
    t.datetime "event_time", null: false
    t.datetime "received_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_key", "event_id"], name: "index_manychat_events_on_account_key_and_event_id", unique: true
    t.index ["event_type", "event_time"], name: "index_manychat_events_on_event_type_and_event_time"
    t.index ["manychat_subscriber_id"], name: "index_manychat_events_on_manychat_subscriber_id"
  end

  create_table "manychat_interactions", force: :cascade do |t|
    t.bigint "manychat_subscriber_id", null: false
    t.string "source", default: "", null: false
    t.datetime "interacted_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "event_type", default: "sheet_row", null: false
    t.index ["interacted_at"], name: "index_manychat_interactions_on_interacted_at"
    t.index ["manychat_subscriber_id", "interacted_at", "source"], name: "index_manychat_interactions_uniqueness", unique: true
    t.index ["manychat_subscriber_id"], name: "index_manychat_interactions_on_manychat_subscriber_id"
  end

  create_table "manychat_match_logs", force: :cascade do |t|
    t.bigint "manychat_subscriber_id", null: false
    t.bigint "user_id"
    t.string "action", null: false
    t.bigint "shopline_customer_id"
    t.string "from_status", null: false
    t.string "to_status", null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.index ["manychat_subscriber_id"], name: "index_manychat_match_logs_on_manychat_subscriber_id"
  end

  create_table "manychat_sources", force: :cascade do |t|
    t.string "key", null: false
    t.string "name", null: false
    t.string "account_key", null: false
    t.string "channel", default: "instagram", null: false
    t.string "content_type"
    t.string "content_ref"
    t.string "campaign_key"
    t.string "topic"
    t.string "trigger_keyword"
    t.string "flow_ns"
    t.string "flow_version"
    t.string "raw_names", default: [], null: false, array: true
    t.string "product_keys", default: [], null: false, array: true
    t.boolean "active", default: true, null: false
    t.text "notes"
    t.bigint "updated_by_user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_manychat_sources_on_key", unique: true
    t.index ["raw_names"], name: "index_manychat_sources_on_raw_names", using: :gin
  end

  create_table "manychat_subscribers", force: :cascade do |t|
    t.string "account_key", null: false
    t.bigint "subscriber_id", null: false
    t.string "ig_username"
    t.bigint "ig_id"
    t.string "name"
    t.datetime "last_interaction_at"
    t.bigint "shopline_customer_id"
    t.jsonb "raw_payload", default: {}, null: false
    t.datetime "last_webhook_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "fields_digest"
    t.datetime "fields_synced_at"
    t.string "status"
    t.datetime "subscribed_at"
    t.string "source"
    t.integer "sheet_rows", default: 0, null: false
    t.datetime "api_checked_at"
    t.string "match_status", default: "unmatched", null: false
    t.string "match_method"
    t.bigint "candidate_customer_ids", default: [], null: false, array: true
    t.bigint "rejected_customer_ids", default: [], null: false, array: true
    t.bigint "legacy_shopline_customer_id"
    t.bigint "match_decided_by_user_id"
    t.datetime "match_decided_at"
    t.jsonb "tags", default: [], null: false
    t.datetime "tags_synced_at"
    t.string "first_observed_source"
    t.datetime "first_observed_at"
    t.index ["account_key", "subscriber_id"], name: "index_manychat_subscribers_on_account_key_and_subscriber_id", unique: true
    t.index ["ig_username"], name: "index_manychat_subscribers_on_ig_username"
    t.index ["match_status"], name: "index_manychat_subscribers_on_match_status"
    t.index ["shopline_customer_id"], name: "index_manychat_subscribers_on_shopline_customer_id"
  end

  create_table "marketing_ai_suggestions", force: :cascade do |t|
    t.string "status", default: "pending", null: false
    t.jsonb "input_snapshot", default: {}, null: false
    t.jsonb "cards", default: [], null: false
    t.jsonb "rejected_cards", default: [], null: false
    t.text "raw_output"
    t.string "error_message"
    t.string "model"
    t.string "rule_version"
    t.datetime "data_as_of"
    t.integer "attempts", default: 0, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.bigint "requested_by_user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_marketing_ai_suggestions_on_created_at"
  end

  create_table "marketing_campaign_draft_members", force: :cascade do |t|
    t.bigint "marketing_campaign_draft_id", null: false
    t.bigint "manychat_subscriber_id"
    t.bigint "shopline_customer_id"
    t.string "identity_key", null: false
    t.jsonb "snapshot", default: {}, null: false
    t.index ["marketing_campaign_draft_id"], name: "idx_campaign_draft_members_on_draft"
  end

  create_table "marketing_campaign_drafts", force: :cascade do |t|
    t.string "name", null: false
    t.text "goal"
    t.string "status", default: "draft", null: false
    t.bigint "marketing_ai_suggestion_id"
    t.integer "card_index"
    t.jsonb "card_snapshot", default: {}, null: false
    t.string "segment_key", null: false
    t.jsonb "segment_params", default: {}, null: false
    t.string "rule_version", null: false
    t.integer "member_count", default: 0, null: false
    t.string "product_keys", default: [], null: false, array: true
    t.bigint "promotion_snapshot_id"
    t.text "copy_text"
    t.string "planned_channel"
    t.date "planned_start_on"
    t.date "planned_end_on"
    t.text "success_metric"
    t.bigint "created_by_user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["marketing_ai_suggestion_id"], name: "index_marketing_campaign_drafts_on_marketing_ai_suggestion_id"
  end

  create_table "membership_level_changes", force: :cascade do |t|
    t.bigint "import_run_id", null: false
    t.string "shopline_id"
    t.string "full_name"
    t.string "email"
    t.string "from_level", null: false
    t.string "to_level", null: false
    t.string "direction", null: false
    t.datetime "changed_at", null: false
    t.index ["changed_at"], name: "index_membership_level_changes_on_changed_at"
    t.index ["direction"], name: "index_membership_level_changes_on_direction"
    t.index ["import_run_id"], name: "index_membership_level_changes_on_import_run_id"
    t.index ["shopline_id"], name: "index_membership_level_changes_on_shopline_id"
  end

  create_table "membership_level_snapshots", force: :cascade do |t|
    t.date "snapshot_date", null: false
    t.jsonb "counts", default: {}, null: false
    t.integer "total", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["snapshot_date"], name: "index_membership_level_snapshots_on_snapshot_date", unique: true
  end

  create_table "message_list_recipients", force: :cascade do |t|
    t.bigint "message_list_id", null: false
    t.string "email", null: false
    t.string "full_name"
    t.string "instagram_account"
    t.string "membership_level"
    t.bigint "shopline_customer_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "segment"
    t.date "maintenance_date"
    t.boolean "content_usage_status", default: false, null: false
    t.boolean "content_restock_reminder", default: false, null: false
    t.boolean "content_product_education", default: false, null: false
    t.boolean "content_promotion_notice", default: false, null: false
    t.boolean "content_upgrade_reminder", default: false, null: false
    t.string "customer_status"
    t.date "next_follow_up_date"
    t.string "line_id"
    t.date "purchased_on"
    t.index ["message_list_id", "email"], name: "index_message_list_recipients_on_message_list_id_and_email", unique: true
    t.index ["message_list_id"], name: "index_message_list_recipients_on_message_list_id"
  end

  create_table "message_lists", force: :cascade do |t|
    t.string "name", null: false
    t.date "sent_on", null: false
    t.string "target_product", null: false
    t.text "source_note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "message_content"
    t.string "source", default: "manual", null: false
  end

  create_table "message_template_blocks", force: :cascade do |t|
    t.bigint "message_template_id", null: false
    t.string "block_type", default: "text", null: false
    t.text "content"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_template_id", "position"], name: "idx_on_message_template_id_position_4cfb0334a7"
    t.index ["message_template_id"], name: "index_message_template_blocks_on_message_template_id"
  end

  create_table "message_template_images", force: :cascade do |t|
    t.string "cloudinary_public_id", null: false
    t.string "url", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "message_template_block_id"
    t.index ["message_template_block_id"], name: "index_message_template_images_on_message_template_block_id"
  end

  create_table "message_templates", force: :cascade do |t|
    t.string "category_key", null: false
    t.string "subcategory"
    t.string "title"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_key", "subcategory", "position"], name: "idx_on_category_key_subcategory_position_4bbf348cdd"
  end

  create_table "mirae_koc_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "mirae_kocs", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "ig_user_id"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.boolean "has_paid_partnership"
    t.integer "post_count"
    t.integer "max_likes"
    t.integer "max_video_views"
    t.datetime "last_post_at"
    t.string "last_post_url"
    t.string "source"
    t.text "notes"
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.string "video_shoot_status", default: "未拍攝", null: false
    t.boolean "email_sent", default: false, null: false
    t.text "logistics_notes"
    t.date "pr_gift_shipped_at"
    t.boolean "hidden", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ig_username"], name: "index_mirae_kocs_on_ig_username", unique: true
  end

  create_table "monthly_report_notes", force: :cascade do |t|
    t.date "report_month", null: false
    t.jsonb "sections", default: {}, null: false
    t.date "data_through"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["report_month"], name: "index_monthly_report_notes_on_report_month", unique: true
  end

  create_table "muse_accounts", force: :cascade do |t|
    t.string "product_name", null: false
    t.string "muse_name"
    t.string "muse_url"
    t.string "email"
    t.string "iphone_password"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "webhook_token"
    t.datetime "last_received_at"
    t.boolean "can_query_members", default: false, null: false
    t.string "referral_code"
    t.boolean "referral_redeemed", default: false, null: false
    t.boolean "can_record_pr_gifts", default: false, null: false
    t.index ["webhook_token"], name: "index_muse_accounts_on_webhook_token", unique: true
  end

  create_table "muse_customer_notes", force: :cascade do |t|
    t.bigint "muse_record_id", null: false
    t.bigint "shopline_customer_id"
    t.string "match_key", null: false
    t.text "note", null: false
    t.string "room"
    t.date "noted_on", null: false
    t.datetime "hidden_at"
    t.string "hidden_by"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["muse_record_id", "match_key"], name: "index_muse_customer_notes_on_muse_record_id_and_match_key", unique: true
    t.index ["muse_record_id"], name: "index_muse_customer_notes_on_muse_record_id"
    t.index ["shopline_customer_id"], name: "index_muse_customer_notes_on_shopline_customer_id"
  end

  create_table "muse_member_queries", force: :cascade do |t|
    t.bigint "muse_account_id", null: false
    t.string "endpoint", null: false
    t.string "ig_accounts", default: [], null: false, array: true
    t.integer "queried_count", default: 0, null: false
    t.integer "found_count", default: 0, null: false
    t.string "ip"
    t.datetime "created_at", null: false
    t.index ["muse_account_id", "created_at"], name: "index_muse_member_queries_on_muse_account_id_and_created_at"
    t.index ["muse_account_id"], name: "index_muse_member_queries_on_muse_account_id"
  end

  create_table "muse_notice_acks", force: :cascade do |t|
    t.bigint "muse_notice_id", null: false
    t.bigint "muse_account_id", null: false
    t.string "status"
    t.text "note"
    t.datetime "first_read_at"
    t.datetime "last_read_at"
    t.datetime "status_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["muse_account_id"], name: "index_muse_notice_acks_on_muse_account_id"
    t.index ["muse_notice_id", "muse_account_id"], name: "index_muse_notice_acks_on_muse_notice_id_and_muse_account_id", unique: true
    t.index ["muse_notice_id"], name: "index_muse_notice_acks_on_muse_notice_id"
  end

  create_table "muse_notices", force: :cascade do |t|
    t.string "title", null: false
    t.text "body", null: false
    t.integer "target_account_ids", default: [], null: false, array: true
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_muse_notices_on_active"
  end

  create_table "muse_records", force: :cascade do |t|
    t.bigint "muse_account_id", null: false
    t.string "external_id"
    t.string "record_type"
    t.string "title"
    t.text "content"
    t.jsonb "payload", default: {}, null: false
    t.datetime "received_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["muse_account_id", "external_id"], name: "index_muse_records_on_muse_account_id_and_external_id", unique: true, where: "(external_id IS NOT NULL)"
    t.index ["muse_account_id"], name: "index_muse_records_on_muse_account_id"
    t.index ["received_at"], name: "index_muse_records_on_received_at"
  end

  create_table "muse_sync_channels", force: :cascade do |t|
    t.string "name", null: false
    t.string "kind", default: "room", null: false
    t.string "frequency", default: "daily", null: false
    t.integer "due_hour", default: 12, null: false
    t.string "record_type"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_muse_sync_channels_on_name", unique: true
  end

  create_table "notifications", force: :cascade do |t|
    t.string "notification_key", null: false
    t.string "kind", null: false
    t.string "category", null: false
    t.string "severity", null: false
    t.string "title", null: false
    t.text "message"
    t.string "subject_type"
    t.string "subject_id"
    t.jsonb "metadata", default: {}, null: false
    t.string "deduplication_key", null: false
    t.string "status", default: "open", null: false
    t.datetime "first_detected_at", null: false
    t.datetime "last_detected_at", null: false
    t.datetime "read_at"
    t.datetime "resolved_at"
    t.datetime "dismissed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "priority", null: false
    t.bigint "owner_user_id"
    t.datetime "due_at"
    t.datetime "snoozed_until"
    t.text "snooze_reason"
    t.string "dismissal_reason"
    t.integer "occurrence_count", default: 1, null: false
    t.text "impact_summary"
    t.text "recommended_action"
    t.text "resolution_reason"
    t.integer "reopened_count", default: 0, null: false
    t.index ["deduplication_key"], name: "idx_notifications_dedup_key_unique_active", unique: true, where: "((status)::text <> ALL (ARRAY[('resolved'::character varying)::text, ('dismissed'::character varying)::text]))"
    t.index ["due_at"], name: "index_notifications_on_due_at"
    t.index ["notification_key"], name: "index_notifications_on_notification_key"
    t.index ["owner_user_id"], name: "index_notifications_on_owner_user_id"
    t.index ["priority"], name: "index_notifications_on_priority"
    t.index ["snoozed_until"], name: "index_notifications_on_snoozed_until"
    t.index ["status", "category"], name: "index_notifications_on_status_and_category"
    t.index ["status", "severity"], name: "index_notifications_on_status_and_severity"
    t.index ["subject_type", "subject_id"], name: "index_notifications_on_subject_type_and_subject_id"
  end

  create_table "omnipotent_notification_statuses", force: :cascade do |t|
    t.string "email", null: false
    t.date "reference_date", null: false
    t.string "status", default: "未通知", null: false
    t.datetime "notified_at"
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "channel"
    t.string "result"
    t.date "contacted_at"
    t.string "product_key", default: "omnipotent", null: false
    t.index ["email", "reference_date", "product_key"], name: "idx_omni_notif_status_unique", unique: true
    t.index ["status"], name: "index_omnipotent_notification_statuses_on_status"
  end

  create_table "order_brief_notes", force: :cascade do |t|
    t.date "report_date", null: false
    t.jsonb "highlights", default: [], null: false
    t.text "crm_todos"
    t.jsonb "actions", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["report_date"], name: "index_order_brief_notes_on_report_date", unique: true
  end

  create_table "order_gift_records", force: :cascade do |t|
    t.string "order_number"
    t.boolean "gift_sent", default: false, null: false
    t.string "gift_note"
    t.string "updated_by"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "custom_message_sent", default: false, null: false
    t.text "follow_up_note"
    t.datetime "followed_up_at"
    t.boolean "first_purchase_message_sent", default: false, null: false
    t.boolean "ig_tagged", default: false, null: false
    t.boolean "community_maintenance_message_sent", default: false, null: false
    t.boolean "health_card_sent", default: false, null: false
    t.boolean "care_message_sent", default: false, null: false
    t.boolean "crm_maintenance_unread", default: false, null: false
    t.index ["order_number"], name: "index_order_gift_records_on_order_number", unique: true
  end

  create_table "page_permissions", force: :cascade do |t|
    t.bigint "role_id", null: false
    t.string "controller_name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["role_id", "controller_name"], name: "index_page_permissions_on_role_and_controller", unique: true
    t.index ["role_id"], name: "index_page_permissions_on_role_id"
  end

  create_table "page_views", force: :cascade do |t|
    t.string "controller_name", null: false
    t.string "action_name", null: false
    t.string "path"
    t.integer "user_id"
    t.datetime "visited_at", null: false
    t.index ["controller_name", "action_name"], name: "index_page_views_on_controller_name_and_action_name"
    t.index ["visited_at"], name: "index_page_views_on_visited_at"
  end

  create_table "photos", force: :cascade do |t|
    t.bigint "album_id", null: false
    t.string "cloudinary_public_id", null: false
    t.string "url", null: false
    t.string "caption"
    t.integer "position", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["album_id", "position"], name: "index_photos_on_album_id_and_position"
    t.index ["album_id"], name: "index_photos_on_album_id"
  end

  create_table "podcast_contacts", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.text "notes"
    t.string "source"
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.boolean "email_sent", default: false, null: false
    t.text "logistics_notes"
    t.date "pr_gift_shipped_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ig_username"], name: "index_podcast_contacts_on_ig_username", unique: true
  end

  create_table "podcast_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "pr_gifts", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.string "product_name", null: false
    t.integer "quantity", default: 1, null: false
    t.string "unit", default: "瓶", null: false
    t.date "given_on", null: false
    t.string "note"
    t.string "created_by"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "kind", default: "公關品", null: false
    t.string "status", default: "confirmed", null: false
    t.string "source"
    t.bigint "muse_account_id"
    t.string "external_id"
    t.string "reason"
    t.string "order_number"
    t.string "ig_account"
    t.datetime "line_notified_at"
    t.string "confirmed_by"
    t.datetime "confirmed_at"
    t.index ["muse_account_id", "external_id"], name: "index_pr_gifts_on_muse_account_id_and_external_id", unique: true, where: "(external_id IS NOT NULL)"
    t.index ["muse_account_id"], name: "index_pr_gifts_on_muse_account_id"
    t.index ["shopline_customer_id", "given_on"], name: "index_pr_gifts_on_shopline_customer_id_and_given_on"
    t.index ["shopline_customer_id"], name: "index_pr_gifts_on_shopline_customer_id"
    t.index ["status"], name: "index_pr_gifts_on_status"
  end

  create_table "product_mapping_components", force: :cascade do |t|
    t.bigint "product_name_mapping_id", null: false
    t.bigint "crm_product_id", null: false
    t.integer "quantity", default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "paid_quantity", default: 1, null: false
    t.integer "gift_quantity", default: 0, null: false
    t.virtual "total_quantity", type: :integer, as: "(paid_quantity + gift_quantity)", stored: true
    t.index ["crm_product_id", "product_name_mapping_id"], name: "idx_pmc_product_mapping", unique: true
    t.index ["crm_product_id"], name: "index_product_mapping_components_on_crm_product_id"
    t.index ["product_name_mapping_id"], name: "idx_pmc_mapping_id"
  end

  create_table "product_name_mapping_logs", force: :cascade do |t|
    t.bigint "product_name_mapping_id", null: false
    t.integer "mapping_version", null: false
    t.string "action", null: false
    t.string "change_source", null: false
    t.string "from_status", null: false
    t.string "to_status", null: false
    t.bigint "old_crm_product_id"
    t.bigint "new_crm_product_id"
    t.bigint "performed_by_user_id"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["action"], name: "index_product_name_mapping_logs_on_action"
    t.index ["change_source"], name: "index_product_name_mapping_logs_on_change_source"
    t.index ["performed_by_user_id"], name: "index_product_name_mapping_logs_on_performed_by_user_id"
    t.index ["product_name_mapping_id", "mapping_version"], name: "idx_pnml_mapping_version"
    t.index ["product_name_mapping_id"], name: "index_product_name_mapping_logs_on_product_name_mapping_id"
  end

  create_table "product_name_mappings", force: :cascade do |t|
    t.string "raw_name", null: false
    t.string "source", null: false
    t.integer "occurrence_count", default: 0, null: false
    t.bigint "crm_product_id"
    t.string "mapping_status", default: "pending", null: false
    t.bigint "suggested_crm_product_id"
    t.string "suggested_confidence"
    t.datetime "reviewed_at"
    t.bigint "reviewed_by_user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["crm_product_id"], name: "index_product_name_mappings_on_crm_product_id"
    t.index ["mapping_status"], name: "index_product_name_mappings_on_mapping_status"
    t.index ["raw_name", "source"], name: "index_product_name_mappings_on_raw_name_and_source", unique: true
    t.index ["source"], name: "index_product_name_mappings_on_source"
    t.index ["suggested_crm_product_id"], name: "index_product_name_mappings_on_suggested_crm_product_id"
  end

  create_table "product_promotion_snapshots", force: :cascade do |t|
    t.string "product_key", limit: 50, null: false
    t.string "product_name", limit: 255, null: false
    t.string "product_url", limit: 500, null: false
    t.integer "regular_price", null: false
    t.integer "sale_price", null: false
    t.decimal "discount_pct", precision: 5, scale: 1, null: false
    t.datetime "scraped_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_key", "scraped_at"], name: "idx_promotion_snapshots_on_product_scraped_at"
  end

  create_table "products", force: :cascade do |t|
    t.string "name"
    t.string "category"
    t.string "status"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "relove_koc_message_templates", force: :cascade do |t|
    t.text "content", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "relove_kocs", force: :cascade do |t|
    t.string "ig_username"
    t.string "ig_full_name"
    t.string "ig_user_id"
    t.string "email"
    t.string "alias"
    t.string "profile_url"
    t.string "status"
    t.boolean "has_paid_partnership"
    t.integer "post_count"
    t.integer "max_likes"
    t.integer "max_video_views"
    t.datetime "last_post_at"
    t.string "last_post_url"
    t.string "source"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "follows_chloe_ig", default: false, null: false
    t.boolean "follows_official_ig", default: false, null: false
    t.string "video_shoot_status", default: "未拍攝", null: false
    t.boolean "email_sent", default: false, null: false
    t.text "logistics_notes"
    t.date "pr_gift_shipped_at"
    t.boolean "hidden", default: false, null: false
    t.index ["ig_username"], name: "index_relove_kocs_on_ig_username", unique: true
  end

  create_table "reply_drafts", force: :cascade do |t|
    t.text "question", null: false
    t.text "answer"
    t.text "final_answer"
    t.string "status", default: "generating", null: false
    t.string "match_ref"
    t.boolean "needs_human", default: false, null: false
    t.string "human_reason"
    t.string "error_message"
    t.bigint "created_by_user_id"
    t.bigint "reviewed_by_user_id"
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "citations", default: {}, null: false
    t.index ["status", "created_at"], name: "index_reply_drafts_on_status_and_created_at"
  end

  create_table "reply_knowledge_items", force: :cascade do |t|
    t.text "question", null: false
    t.text "answer", null: false
    t.string "source", default: "chloe", null: false
    t.string "status", default: "approved", null: false
    t.bigint "reviewed_by_user_id"
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["status"], name: "index_reply_knowledge_items_on_status"
  end

  create_table "report_caches", force: :cascade do |t|
    t.string "name", null: false
    t.string "stamp", null: false
    t.binary "payload", null: false
    t.datetime "computed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_report_caches_on_name", unique: true
  end

  create_table "roles", force: :cascade do |t|
    t.string "key", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_roles_on_key", unique: true
  end

  create_table "seo_daily_metrics", force: :cascade do |t|
    t.string "site", null: false
    t.date "date", null: false
    t.integer "clicks", default: 0, null: false
    t.integer "impressions", default: 0, null: false
    t.decimal "ctr", precision: 8, scale: 6
    t.decimal "position", precision: 8, scale: 2
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "ga_sessions"
    t.integer "ga_purchases"
    t.decimal "ga_revenue", precision: 12, scale: 2
    t.integer "referred_sessions"
    t.integer "referred_purchases"
    t.decimal "referred_revenue", precision: 12, scale: 2
    t.index ["site", "date"], name: "index_seo_daily_metrics_on_site_and_date", unique: true
  end

  create_table "seo_reports", force: :cascade do |t|
    t.date "report_date", null: false
    t.string "status", default: "running", null: false
    t.jsonb "data", default: {}, null: false
    t.text "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["report_date"], name: "index_seo_reports_on_report_date", unique: true
  end

  create_table "seo_site_audits", force: :cascade do |t|
    t.string "site", null: false
    t.date "audited_on", null: false
    t.integer "pages_checked", default: 0, null: false
    t.integer "pages_skipped", default: 0, null: false
    t.jsonb "issues", default: [], null: false
    t.jsonb "insights", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["site", "audited_on"], name: "index_seo_site_audits_on_site_and_audited_on", unique: true
  end

  create_table "shopline_customer_health_assessments", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.string "interaction_level"
    t.text "main_health_goal"
    t.text "summary_notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["shopline_customer_id"], name: "idx_on_shopline_customer_id_03d1184d99"
  end

  create_table "shopline_customer_health_questionnaires", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.integer "height_cm"
    t.decimal "weight_kg", precision: 5, scale: 1
    t.integer "body_fat_percentage"
    t.string "work_type"
    t.date "birthdate"
    t.string "marital_status"
    t.integer "family_members_count"
    t.text "family_members_details"
    t.string "sleep_time"
    t.string "wake_time"
    t.integer "water_intake_ml"
    t.string "diet_type", default: [], array: true
    t.boolean "take_chinese_medicine"
    t.boolean "bought_our_products"
    t.boolean "bought_other_supplements"
    t.text "previous_weight_loss_methods"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "purchase_reason"
    t.boolean "currently_weight_loss"
    t.string "diet_type_other"
    t.index ["shopline_customer_id"], name: "idx_on_shopline_customer_id_6d5178055d"
  end

  create_table "shopline_customers", force: :cascade do |t|
    t.string "shopline_id"
    t.string "full_name"
    t.string "email"
    t.datetime "joined_at"
    t.string "join_source"
    t.string "language"
    t.integer "order_count"
    t.decimal "total_amount", precision: 10, scale: 2
    t.decimal "issued_shopping_credits", precision: 10, scale: 2
    t.decimal "deducted_shopping_credits", precision: 10, scale: 2
    t.decimal "used_shopping_credits", precision: 10, scale: 2
    t.decimal "current_shopping_credits", precision: 10, scale: 2
    t.integer "issued_points"
    t.integer "deducted_points"
    t.integer "used_points"
    t.integer "current_points"
    t.boolean "is_member"
    t.datetime "member_registered_at"
    t.string "member_registration_source"
    t.string "facebook_id"
    t.string "line_id"
    t.boolean "blacklisted"
    t.boolean "has_password"
    t.boolean "accept_email_marketing"
    t.boolean "accept_sms_marketing"
    t.boolean "accept_fb_marketing"
    t.boolean "accept_line_marketing"
    t.boolean "accept_whatsapp_marketing"
    t.datetime "last_login_at"
    t.string "phone"
    t.string "country_code"
    t.string "mobile_phone"
    t.string "recipient_name"
    t.string "recipient_phone"
    t.string "address_1"
    t.string "address_2"
    t.string "city"
    t.string "state"
    t.string "postal_code"
    t.string "country"
    t.string "membership_level"
    t.date "membership_expiry_date"
    t.string "gender"
    t.date "birthdate"
    t.string "instagram_account"
    t.text "tags"
    t.text "notes"
    t.string "utm_source"
    t.string "utm_medium"
    t.string "utm_source_medium"
    t.string "utm_campaign"
    t.string "utm_term"
    t.string "utm_content"
    t.datetime "utm_clicked_at"
    t.string "referrer_name"
    t.string "referrer_email"
    t.string "referrer_phone"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "personal_note"
    t.bigint "import_run_id"
    t.string "source_row_hash"
    t.index "lower(TRIM(BOTH FROM email))", name: "index_shopline_customers_on_lower_trim_email"
    t.index ["email"], name: "index_shopline_customers_on_email", unique: true, where: "(email IS NOT NULL)"
    t.index ["import_run_id"], name: "index_shopline_customers_on_import_run_id"
    t.index ["membership_level"], name: "index_shopline_customers_on_membership_level"
    t.index ["mobile_phone"], name: "index_shopline_customers_on_mobile_phone"
    t.index ["shopline_id"], name: "index_shopline_customers_on_shopline_id", unique: true
    t.index ["source_row_hash"], name: "index_shopline_customers_on_source_row_hash", unique: true
    t.index ["total_amount"], name: "index_shopline_customers_on_total_amount"
  end

  create_table "shopline_orders", force: :cascade do |t|
    t.string "order_number"
    t.string "product_name"
    t.string "email"
    t.string "instagram_account"
    t.string "payment_status"
    t.string "order_status"
    t.decimal "total_amount", precision: 10, scale: 2
    t.integer "quantity"
    t.string "customer_name"
    t.string "payment_method"
    t.datetime "order_date"
    t.string "utm_source"
    t.string "utm_medium"
    t.string "utm_source_medium"
    t.string "utm_campaign"
    t.string "utm_term"
    t.string "utm_content"
    t.datetime "utm_clicked_at"
    t.string "membership_level"
    t.bigint "shopline_customer_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "import_run_id"
    t.integer "source_year"
    t.integer "source_month"
    t.string "source_row_hash"
    t.decimal "checkout_amount", precision: 10, scale: 2
    t.string "city"
    t.index ["checkout_amount"], name: "index_shopline_orders_on_checkout_amount"
    t.index ["city"], name: "index_shopline_orders_on_city"
    t.index ["email", "order_date"], name: "index_shopline_orders_on_email_and_order_date"
    t.index ["email", "order_number"], name: "index_shopline_orders_on_email_and_order_number"
    t.index ["email"], name: "index_shopline_orders_on_email"
    t.index "lower(TRIM(BOTH FROM email))", name: "index_shopline_orders_on_lower_trim_email"
    t.index ["import_run_id"], name: "index_shopline_orders_on_import_run_id"
    t.index ["order_date"], name: "index_shopline_orders_on_order_date"
    t.index ["order_number"], name: "index_shopline_orders_on_order_number"
    t.index ["product_name"], name: "index_shopline_orders_on_product_name_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["shopline_customer_id"], name: "index_shopline_orders_on_shopline_customer_id"
    t.index ["source_row_hash"], name: "index_shopline_orders_on_source_row_hash", unique: true
    t.index ["source_year", "source_month"], name: "index_shopline_orders_on_source_year_and_source_month"
  end

  create_table "shopline_orders_dedupe_backups", force: :cascade do |t|
    t.bigint "original_id", null: false
    t.bigint "kept_id", null: false
    t.string "dedupe_run_id", null: false
    t.string "order_number"
    t.string "product_name"
    t.integer "quantity"
    t.decimal "checkout_amount", precision: 14, scale: 2
    t.decimal "total_amount", precision: 14, scale: 2
    t.string "email"
    t.datetime "order_date"
    t.bigint "import_run_id"
    t.datetime "created_at", null: false
    t.datetime "restored_at"
    t.index ["dedupe_run_id", "restored_at"], name: "idx_on_dedupe_run_id_restored_at_7ff29b7b04"
    t.index ["dedupe_run_id"], name: "index_shopline_orders_dedupe_backups_on_dedupe_run_id"
    t.index ["original_id"], name: "index_shopline_orders_dedupe_backups_on_original_id"
  end

  create_table "storage_cn_transactions", force: :cascade do |t|
    t.integer "storage_cn_id"
    t.string "transaction_type"
    t.integer "qty"
    t.string "note"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.string "whodunnit"
    t.date "arrived_at"
    t.string "batch_number"
    t.text "qty_partial_before"
    t.text "qty_partial_after"
    t.integer "qty_before"
  end

  create_table "storage_cns", force: :cascade do |t|
    t.integer "seq"
    t.string "item_no"
    t.string "place"
    t.string "qty"
    t.text "remark"
    t.boolean "notice"
    t.integer "warn"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "part_number"
    t.text "estimated_arrival_date"
    t.integer "qty_full", default: 0
    t.text "qty_partial"
    t.text "made_in"
    t.string "material_size"
    t.text "customer_orders"
  end

  create_table "storage_transactions", force: :cascade do |t|
    t.integer "storage_id"
    t.string "transaction_type"
    t.integer "qty"
    t.string "note"
    t.string "whodunnit"
    t.date "arrived_at"
    t.string "batch_number"
    t.text "qty_partial_before"
    t.text "qty_partial_after"
    t.integer "qty_before"
    t.datetime "created_at"
    t.datetime "updated_at"
  end

  create_table "storages", force: :cascade do |t|
    t.string "seq"
    t.string "itemno"
    t.string "place"
    t.string "qty"
    t.text "remark"
    t.boolean "notice"
    t.integer "warn"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "part_number"
    t.text "estimated_arrival_date"
    t.text "made_in"
    t.string "material_size"
    t.text "customer_orders"
    t.integer "qty_full", default: 0
    t.text "qty_partial"
  end

  create_table "subscriptions", force: :cascade do |t|
    t.bigint "shopline_customer_id", null: false
    t.string "product_name", null: false
    t.string "product_series"
    t.integer "frequency_days", null: false
    t.decimal "discount_rate", precision: 4, scale: 2, null: false
    t.decimal "unit_price", precision: 10, scale: 2, null: false
    t.integer "quantity", default: 1, null: false
    t.string "status", default: "active", null: false
    t.date "started_on", null: false
    t.date "next_due_on", null: false
    t.integer "completed_periods", default: 0, null: false
    t.integer "min_periods", default: 3, null: false
    t.text "notes"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["next_due_on"], name: "index_subscriptions_on_next_due_on"
    t.index ["product_series"], name: "index_subscriptions_on_product_series"
    t.index ["shopline_customer_id"], name: "index_subscriptions_on_shopline_customer_id"
    t.index ["status"], name: "index_subscriptions_on_status"
  end

  create_table "sync_runs", force: :cascade do |t|
    t.string "source", null: false
    t.string "status", default: "running", null: false
    t.datetime "started_at", null: false
    t.datetime "finished_at"
    t.jsonb "error_messages", default: [], null: false
    t.jsonb "meta", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["source", "created_at"], name: "index_sync_runs_on_source_and_created_at"
  end

  create_table "tag_extraction_recipients", force: :cascade do |t|
    t.bigint "tag_extraction_run_id", null: false
    t.string "category", null: false
    t.string "email", null: false
    t.string "full_name"
    t.string "line_id"
    t.string "purchase_month"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "product_name"
    t.index ["tag_extraction_run_id", "category", "email"], name: "index_tag_extraction_recipients_on_run_category_email", unique: true
    t.index ["tag_extraction_run_id"], name: "index_tag_extraction_recipients_on_tag_extraction_run_id"
  end

  create_table "tag_extraction_runs", force: :cascade do |t|
    t.date "range_start", null: false
    t.date "range_end", null: false
    t.integer "customer_count", default: 0, null: false
    t.jsonb "category_counts", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "tagged", default: false, null: false
    t.string "note"
  end

  create_table "threads_analyses", force: :cascade do |t|
    t.date "fetched_on", null: false
    t.text "ai_summary"
    t.jsonb "stats_json", default: []
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fetched_on"], name: "index_threads_analyses_on_fetched_on", unique: true
  end

  create_table "threads_fetch_logs", force: :cascade do |t|
    t.string "category", null: false
    t.string "search_queries", default: [], null: false, array: true
    t.datetime "fetched_at", null: false
    t.integer "result_count", default: 0, null: false
    t.string "status", default: "success", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category", "fetched_at"], name: "index_threads_fetch_logs_on_category_and_fetched_at"
  end

  create_table "threads_posts", force: :cascade do |t|
    t.string "post_id", null: false
    t.string "username"
    t.string "full_name"
    t.text "text_content"
    t.integer "like_count", default: 0
    t.integer "reply_count", default: 0
    t.integer "repost_count", default: 0
    t.string "post_url"
    t.string "keyword"
    t.datetime "posted_at"
    t.date "fetched_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hidden", default: false, null: false
    t.boolean "commented", default: false, null: false
    t.integer "interaction_score", default: 0, null: false
    t.string "matched_keywords", default: [], null: false, array: true
    t.string "matched_categories", default: [], null: false, array: true
    t.index ["fetched_on"], name: "index_threads_posts_on_fetched_on"
    t.index ["hidden"], name: "index_threads_posts_on_hidden"
    t.index ["interaction_score"], name: "index_threads_posts_on_interaction_score"
    t.index ["keyword"], name: "index_threads_posts_on_keyword"
    t.index ["post_id"], name: "index_threads_posts_on_post_id", unique: true
  end

  create_table "unpaid_case_contacts", force: :cascade do |t|
    t.bigint "unpaid_case_id", null: false
    t.bigint "user_id"
    t.string "channel"
    t.string "result"
    t.text "note"
    t.datetime "contacted_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["unpaid_case_id"], name: "index_unpaid_case_contacts_on_unpaid_case_id"
  end

  create_table "unpaid_cases", force: :cascade do |t|
    t.string "email", null: false
    t.date "case_date", null: false
    t.string "customer_name"
    t.string "phone"
    t.string "instagram_account"
    t.string "membership_level"
    t.bigint "shopline_customer_id"
    t.datetime "first_ordered_at"
    t.decimal "amount", precision: 10, scale: 2
    t.string "items_summary"
    t.string "payment_methods", default: [], array: true
    t.string "payment_statuses", default: [], array: true
    t.integer "attempts", default: 0, null: false
    t.string "reason"
    t.string "status", default: "pending", null: false
    t.string "excluded_reason"
    t.boolean "given_up", default: false, null: false
    t.datetime "contacted_at"
    t.bigint "contacted_by_id"
    t.integer "contact_count", default: 0, null: false
    t.string "last_contact_result"
    t.string "paid_order_number"
    t.datetime "paid_at"
    t.boolean "paid_same_order", default: false, null: false
    t.decimal "paid_amount", precision: 10, scale: 2
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["case_date"], name: "index_unpaid_cases_on_case_date"
    t.index ["email", "case_date"], name: "index_unpaid_cases_on_email_and_case_date", unique: true
    t.index ["status"], name: "index_unpaid_cases_on_status"
  end

  create_table "unpaid_orders", force: :cascade do |t|
    t.string "order_number", null: false
    t.datetime "ordered_at"
    t.date "order_date"
    t.string "email"
    t.string "customer_name"
    t.string "phone"
    t.string "instagram_account"
    t.string "membership_level"
    t.string "city"
    t.string "payment_status"
    t.string "payment_method"
    t.decimal "total_amount", precision: 10, scale: 2
    t.jsonb "items", default: [], null: false
    t.bigint "shopline_customer_id"
    t.bigint "unpaid_case_id"
    t.bigint "import_run_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_unpaid_orders_on_email"
    t.index ["order_number"], name: "index_unpaid_orders_on_order_number", unique: true
    t.index ["unpaid_case_id"], name: "index_unpaid_orders_on_unpaid_case_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "username", default: "", null: false
    t.bigint "role_id"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["role_id"], name: "index_users_on_role_id"
    t.index ["username"], name: "index_users_on_username", unique: true
  end

  create_table "versions", force: :cascade do |t|
    t.string "item_type", null: false
    t.bigint "item_id", null: false
    t.string "event", null: false
    t.string "whodunnit"
    t.text "object"
    t.datetime "created_at", precision: nil
    t.text "object_changes"
    t.index ["item_type", "item_id"], name: "index_versions_on_item_type_and_item_id"
  end

  create_table "weekly_briefing_todos", force: :cascade do |t|
    t.bigint "weekly_briefing_id", null: false
    t.string "dedupe_key", null: false
    t.string "title", null: false
    t.text "description"
    t.string "priority", default: "medium", null: false
    t.string "suggested_role"
    t.date "due_date"
    t.text "data_issue"
    t.text "target_segment"
    t.jsonb "target_query", default: {}, null: false
    t.integer "target_count"
    t.string "expected_kpi"
    t.string "status", default: "pending", null: false
    t.datetime "completed_at"
    t.string "source", default: "weekly_briefing", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["weekly_briefing_id", "dedupe_key"], name: "idx_wb_todos_on_briefing_and_dedupe", unique: true
    t.index ["weekly_briefing_id"], name: "index_weekly_briefing_todos_on_weekly_briefing_id"
  end

  create_table "weekly_briefings", force: :cascade do |t|
    t.date "week_start", null: false
    t.date "week_end", null: false
    t.string "status", default: "pending", null: false
    t.jsonb "metrics", default: {}, null: false
    t.jsonb "ai_report", default: {}, null: false
    t.text "error_message"
    t.string "model"
    t.string "prompt_version"
    t.datetime "generated_at"
    t.jsonb "meta", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "regeneration_started_at"
    t.index ["week_start"], name: "index_weekly_briefings_on_week_start", unique: true
  end

  add_foreign_key "albums", "shopline_customers"
  add_foreign_key "crm_customer_product_cycles", "users", column: "assigned_to_user_id"
  add_foreign_key "crm_customer_product_follow_up_events", "crm_customer_product_cycles", column: "cycle_id"
  add_foreign_key "crm_customer_product_follow_up_events", "livestreams"
  add_foreign_key "crm_customer_product_follow_up_events", "users", column: "performed_by_user_id"
  add_foreign_key "crm_livestream_outreach_tasks", "crm_customer_product_cycles"
  add_foreign_key "crm_livestream_outreach_tasks", "livestreams"
  add_foreign_key "crm_livestream_outreach_tasks", "users", column: "assigned_to_user_id"
  add_foreign_key "crm_livestream_outreach_tasks", "users", column: "created_by_user_id"
  add_foreign_key "crm_product_aliases", "crm_products"
  add_foreign_key "crm_products", "users", column: "inventory_status_updated_by_id"
  add_foreign_key "crm_products", "users", column: "reviewed_by_user_id"
  add_foreign_key "faq_images", "faqs"
  add_foreign_key "faqs", "faq_categories"
  add_foreign_key "group_buy_detections", "ig_posts"
  add_foreign_key "health_assessment_products", "products"
  add_foreign_key "health_assessment_products", "shopline_customer_health_assessments"
  add_foreign_key "ig_broadcast_recipients", "ig_broadcasts", on_delete: :cascade
  add_foreign_key "ig_broadcast_recipients", "ig_conversations", on_delete: :nullify
  add_foreign_key "ig_broadcast_templates", "users"
  add_foreign_key "ig_broadcasts", "ig_broadcast_templates", on_delete: :nullify
  add_foreign_key "ig_broadcasts", "users", column: "created_by_id"
  add_foreign_key "ig_messages", "ig_conversations"
  add_foreign_key "ig_messages", "users", column: "sent_by_user_id"
  add_foreign_key "ig_posts", "ig_profiles"
  add_foreign_key "ig_snapshots", "ig_profiles"
  add_foreign_key "kol_buzz_checks", "kol_candidates"
  add_foreign_key "kol_metric_snapshots", "kol_candidates"
  add_foreign_key "kol_quote_items", "kol_candidates"
  add_foreign_key "list_requests", "message_lists"
  add_foreign_key "list_requests", "users"
  add_foreign_key "livestream_gifts", "livestreams"
  add_foreign_key "livestream_images", "livestreams"
  add_foreign_key "livestream_products", "livestreams"
  add_foreign_key "livestreams", "users", column: "owner_user_id"
  add_foreign_key "livestreams", "users", column: "review_completed_by_user_id"
  add_foreign_key "manychat_events", "manychat_subscribers"
  add_foreign_key "manychat_interactions", "manychat_subscribers"
  add_foreign_key "manychat_match_logs", "manychat_subscribers"
  add_foreign_key "manychat_subscribers", "shopline_customers"
  add_foreign_key "marketing_campaign_draft_members", "marketing_campaign_drafts"
  add_foreign_key "marketing_campaign_drafts", "marketing_ai_suggestions"
  add_foreign_key "membership_level_changes", "import_runs"
  add_foreign_key "message_list_recipients", "message_lists"
  add_foreign_key "message_template_blocks", "message_templates"
  add_foreign_key "message_template_images", "message_template_blocks"
  add_foreign_key "muse_customer_notes", "muse_records", on_delete: :cascade
  add_foreign_key "muse_member_queries", "muse_accounts", on_delete: :cascade
  add_foreign_key "muse_notice_acks", "muse_accounts", on_delete: :cascade
  add_foreign_key "muse_notice_acks", "muse_notices", on_delete: :cascade
  add_foreign_key "muse_records", "muse_accounts"
  add_foreign_key "notifications", "users", column: "owner_user_id"
  add_foreign_key "page_permissions", "roles"
  add_foreign_key "photos", "albums"
  add_foreign_key "pr_gifts", "shopline_customers"
  add_foreign_key "product_mapping_components", "crm_products"
  add_foreign_key "product_mapping_components", "product_name_mappings"
  add_foreign_key "product_name_mapping_logs", "crm_products", column: "new_crm_product_id"
  add_foreign_key "product_name_mapping_logs", "crm_products", column: "old_crm_product_id"
  add_foreign_key "product_name_mapping_logs", "product_name_mappings"
  add_foreign_key "product_name_mapping_logs", "users", column: "performed_by_user_id"
  add_foreign_key "product_name_mappings", "crm_products"
  add_foreign_key "product_name_mappings", "crm_products", column: "suggested_crm_product_id"
  add_foreign_key "product_name_mappings", "users", column: "reviewed_by_user_id"
  add_foreign_key "shopline_customer_health_assessments", "shopline_customers"
  add_foreign_key "shopline_customer_health_questionnaires", "shopline_customers"
  add_foreign_key "shopline_orders", "shopline_customers"
  add_foreign_key "tag_extraction_recipients", "tag_extraction_runs"
  add_foreign_key "unpaid_case_contacts", "unpaid_cases"
  add_foreign_key "unpaid_orders", "unpaid_cases"
  add_foreign_key "users", "roles"
  add_foreign_key "weekly_briefing_todos", "weekly_briefings"
end

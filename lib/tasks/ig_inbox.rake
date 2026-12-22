# frozen_string_literal: true
#
# IG 收件匣（/ig_inbox）：用 Meta 對話 API 抓 IG 私訊，老闆在 CRM 直接回。
# 需要 ENV：META_IG_ACCOUNTS（見 IgInbox::Client）、ANTHROPIC_API_KEY（分類與每日總結）。
# 每小時跑 ig_inbox:sync（私訊＋今天的貼文／限動成效）：Render Cron「bundle exec rake ig_inbox:sync」"0 * * * *"；
# manychat:sync 最後也會呼叫（兩個都開也沒關係，10 分鐘內重複的會跳過）。
namespace :ig_inbox do
  desc "同步 IG 私訊、抓今天的貼文／限動成效；早上 8 點後順便整理前一天"
  task sync: :environment do
    if IgInbox::Client.accounts.empty?
      puts "[ig_inbox:sync] META_IG_ACCOUNTS 未設定，略過"
      next
    end

    # 成效先跑（失敗只印出來）；私訊同步失敗會讓整個 task 失敗
    begin
      IgInsightsLiveJob.perform_now
      puts "[ig_inbox:sync] 今天成效 #{SyncRun.where(source: 'ig_insights_live').order(:id).last&.meta}"
    rescue StandardError => e
      puts "[ig_inbox:sync] 今天成效失敗：#{e.class}: #{e.message}"
    end
    IgInboxSyncJob.perform_now
    puts "[ig_inbox:sync] #{SyncRun.where(source: 'ig_inbox').order(:id).last&.meta}"
    if Time.current.hour >= 8 && !AiReports.paused?
      digest = IgInbox::Digest.call(Date.current - 1)
      puts "[ig_inbox:sync] #{digest.day} 每日整理 #{digest.status} #{digest.error_message}"
    end
  end

  desc "抓 IG 官方成效數據（帳號每日／貼文／限動）存 ig_insight_snapshots；seo:daily 每天 10:00 會自動跑"
  task insights: :environment do
    puts IgInbox::Insights.call.inspect
  end

  desc "整理某天的 IG 私訊（DATE=2026-11-01，預設昨天；FORCE=1 重做）"
  task digest: :environment do
    day = ENV["DATE"].present? ? Date.parse(ENV["DATE"]) : Date.current - 1
    digest = IgInbox::Digest.call(day, force: ENV["FORCE"].present?)
    puts "#{digest.day} #{digest.status} #{digest.error_message}"
    puts digest.overview
    digest.suggestions.each { |s| puts "- #{s['title']}：#{s['detail']}" }
  end

  # 設定用：Graph API Explorer 拿到的使用者權杖（1–2 小時就過期）→ 長效使用者權杖 → 不會過期的 Page token，
  # 印出 META_IG_ACCOUNTS 要填的 JSON。需要 META_APP_ID、META_APP_SECRET。
  desc "把使用者權杖換成 Page token，印出 META_IG_ACCOUNTS（USER_TOKEN=... ONLY=chloechao0527）"
  task page_tokens: :environment do
    require "net/http"
    get = ->(path, params) do
      uri = URI("https://graph.facebook.com/#{IgInbox::Client.version}/#{path}?#{URI.encode_www_form(params)}")
      body = JSON.parse(Net::HTTP.get_response(uri).body)
      abort "Meta API 錯誤：#{body.dig('error', 'message')}" if body["error"]
      body
    end

    long = get.call("oauth/access_token", grant_type: "fb_exchange_token", client_id: ENV.fetch("META_APP_ID"),
                                          client_secret: ENV.fetch("META_APP_SECRET"), fb_exchange_token: ENV.fetch("USER_TOKEN"))
    pages = get.call("me/accounts", fields: "id,name,access_token,instagram_business_account{id,username}",
                                    access_token: long["access_token"], limit: 100)["data"]
    accounts = pages.filter_map do |p|
      ig = p["instagram_business_account"]
      next puts("（略過粉專 #{p['name']}：沒有連 IG 專業帳號）") unless ig

      { key: ig["username"], page_id: p["id"], ig_user_id: ig["id"], token: p["access_token"] }
    end
    # ONLY=chloechao0527：只留這個帳號（逗號分隔可多個）；MERGE=1 跟現有 META_IG_ACCOUNTS 合併後輸出整串
    only = ENV["ONLY"].to_s.split(",").map { |k| k.strip.delete_prefix("@").downcase }.compact_blank
    accounts.select! { |a| only.include?(a[:key].downcase) } if only.any?
    puts "\n找到 #{accounts.size} 個 IG 帳號：#{accounts.map { |a| "@#{a[:key]}" }.join('、')}"
    if ENV["MERGE"].present?
      # MERGE=1：跟目前的 META_IG_ACCOUNTS 合併（同 key 換成新的粉專權杖、新的加在後面、其他不動），輸出整串直接取代
      merged = IgInbox::Client.merge_accounts(ENV["META_IG_ACCOUNTS"], accounts)
      puts "合併後共 #{merged.size} 個：#{merged.map { |a| "@#{a['key']}#{a['page_id'].present? ? '' : '（沒粉專）'}" }.join('、')}"
      puts "整串取代 Render 的 META_IG_ACCOUNTS（網站 st-crm-v2 和 Environment Group meta-ig 兩處）：\n\n#{merged.to_json}"
    else
      puts "只留要用的帳號，整串貼到 Render 的 META_IG_ACCOUNTS：\n\n#{accounts.to_json}"
    end
  end
end

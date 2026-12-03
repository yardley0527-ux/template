# frozen_string_literal: true

# 營運資料同步（給 Render Cron Job 用；本機也可手動跑）。
# 排程：Render「Daily Brief」cron 每天 UTC 23:30 跑 ops:sync ops:briefing。
# 頁面上的背景備援同步已移除（曾在 512MB web instance 觸發 OOM）；
# 臨時要更新用首頁的手動同步按鈕。
namespace :ops do
  desc "同步部門日誌 Google Sheets 與年度行事曆 Excel"
  task sync: :environment do
    dept = DepartmentSheetSync.call
    dept.each do |department, result|
      status = result[:error] ? "FAILED: #{result[:error]}" : "#{result[:dates]} days"
      puts "[ops:sync] #{department}: #{status}"
    end

    annual = AnnualCalendarSync.call
    puts "[ops:sync] 年度行事曆: #{annual[:error] || "#{annual[:events]} events"}"

    inventory = DandyInventorySync.call
    puts "[ops:sync] 產品庫存表: #{inventory[:error] || 'ok'}"

    # 只在 DANDY 表同步成功時才套用到 crm_products，避免拿舊快照的過期資料覆蓋。
    product_sync = inventory[:error].nil? ? CrmProductInventorySync.call : { error: "skipped (dandy sync failed)" }
    if product_sync[:error]
      puts "[ops:sync] crm_products 庫存狀態同步: #{product_sync[:error]}"
    else
      puts "[ops:sync] crm_products 庫存狀態同步: 更新 #{product_sync[:updated].size} 項" \
           "#{product_sync[:unmapped_names].any? ? "，未對應品名：#{product_sync[:unmapped_names].join('、')}" : ''}"
    end

    returns = MaliciousReturnSync.call
    puts "[ops:sync] 惡意退貨黑名單: " +
         (returns[:error] || "新加入 #{returns[:added].size} 人#{"（#{returns[:added].join('、')}）" if returns[:added].any?}" \
                             "#{"，對不到 #{returns[:unmatched].size} 列" if returns[:unmatched].any?}")

    failures = dept.count { |_, r| r[:error] } + (annual[:error] ? 1 : 0) + (inventory[:error] ? 1 : 0) +
               (product_sync[:error] && inventory[:error].nil? ? 1 : 0) + (returns[:error] ? 1 : 0)
    abort("[ops:sync] #{failures} source(s) failed") if failures.positive?
  end

  # Render Cron Job：每天台北 07:30（UTC 23:30，cron "30 23 * * *"）
  # command: bundle exec rake ops:sync ops:briefing —— 先抓最新日誌再生成晨報
  desc "生成今日 AI 晨報（讀部門日誌＋行事曆，落地 daily_briefings）"
  task briefing: :environment do
    if DailyBriefingService.paused?
      puts "[ops:briefing] #{AiReports::PAUSED_NOTE}，略過"
      next
    end

    briefing = DailyBriefingService.call
    if briefing.status == "success"
      puts "[ops:briefing] #{briefing.briefing_date}: summary=#{briefing.summary.size} " \
           "dropped=#{briefing.dropped_balls.size} pending=#{briefing.pending_decisions.size}"
    else
      abort("[ops:briefing] FAILED: #{briefing.error_message}")
    end
  end
end

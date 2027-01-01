# path: app/jobs/import_paid_orders_job.rb

class ImportPaidOrdersJob < ApplicationJob
  queue_as :default

  def perform(file_path, source_year:, source_month: nil)
    Rails.logger.info "[ImportPaidOrdersJob] starting file=#{file_path} year=#{source_year} month=#{source_month.inspect}"

    run = Importing::PaidOrdersWorkbookImporter.new(
      file_path: file_path,
      source_year: source_year,
      source_month: source_month,
      verbose: false
    ).call

    Rails.logger.info "[ImportPaidOrdersJob] done run_id=#{run.id} processed=#{run.processed_rows} upserted=#{run.upserted_rows} errors=#{run.error_rows}"

    CustomerPurchaseSummaryRefreshService.call
    Rails.logger.info "[ImportPaidOrdersJob] purchase summary refreshed"

    CustomerSeriesLoyaltyRefreshService.call
    Rails.logger.info "[ImportPaidOrdersJob] series loyalty refreshed"

    # 首購產品分析結果表：整批在資料庫裡用 SQL 重算（不載入訂單到 web 程序）；失敗只記 log
    begin
      CustomerCohortStatsRefreshService.call
      Rails.logger.info "[ImportPaidOrdersJob] customer cohort stats refreshed"
    rescue => e
      Rails.logger.warn "[ImportPaidOrdersJob] customer cohort stats refresh failed: #{e.class} - #{e.message}"
    end

    # 依新訂單自動補「購買過苼莛的產品」標籤（所有產品）。失敗只記 log，不影響匯入結果。
    begin
      CustomerProductTagSync.call
      Rails.logger.info "[ImportPaidOrdersJob] product tags synced"
    rescue => e
      Rails.logger.warn "[ImportPaidOrdersJob] product tag sync failed: #{e.class} - #{e.message}"
    end

    # 財務退貨表上標「惡意退貨」的客人勾黑名單（新匯入的訂單可能剛好對得上）。失敗只記在 SyncRun。
    returns = MaliciousReturnSync.call
    Rails.logger.info "[ImportPaidOrdersJob] malicious returns: #{returns[:error] || "added #{returns[:added].size}"}"

    # 購物金高依賴的客人自動貼負向標籤（要排在 LINE 通知前面，剛貼標的人才不會又被列進去）。失敗只記 log。
    begin
      tagged = NegativeTagSync.call
      Rails.logger.info "[ImportPaidOrdersJob] negative tags added: #{tagged[:added].size}"
    rescue => e
      Rails.logger.warn "[ImportPaidOrdersJob] negative tag sync failed: #{e.class} - #{e.message}"
    end

    # 皇冠會員（💎 鑽石 3 萬／👑 黃金 2 萬，連續 2 個月）重算。失敗只記 log。
    begin
      crown = CrownMemberSync.call
      Rails.logger.info "[ImportPaidOrdersJob] crown members: diamond #{crown[:diamond]} / gold #{crown[:gold]} / lapsed #{crown[:lapsed]} (changes #{crown[:changes].size})"
    rescue => e
      Rails.logger.warn "[ImportPaidOrdersJob] crown member sync failed: #{e.class} - #{e.message}"
    end

    # 傳訊名單自動標「已買」：近 7 天買了名單目標商品、但名單還沒傳的人（原本要手動跑 message_lists:mark_purchased）。失敗只記 log。
    begin
      marked = MessageLists::MarkPurchased.recent
      Rails.logger.info "[ImportPaidOrdersJob] message lists marked purchased: #{marked.sum { |r| r[:recipients].size }} recipient(s) on #{marked.map { |r| r[:list].id }.uniq.size} list(s)"
    rescue => e
      Rails.logger.warn "[ImportPaidOrdersJob] mark purchased failed: #{e.class} - #{e.message}"
    end

    # 未付款客人：看有沒有自己付掉／聯絡後回來買（/unpaid_orders）。失敗只記 log。
    begin
      unpaid = UnpaidOrders::Resolve.call
      Rails.logger.info "[ImportPaidOrdersJob] unpaid cases resolved: #{unpaid[:resolved]}"
    rescue => e
      Rails.logger.warn "[ImportPaidOrdersJob] unpaid resolve failed: #{e.class} - #{e.message}"
    end

    # 會員分群（五段）先算好存起來，第一個打開頁面的人不用等。失敗只記 log。
    begin
      MemberSegments.cached
    rescue => e
      Rails.logger.warn "[ImportPaidOrdersJob] member segments warm failed: #{e.class} - #{e.message}"
    end

    # 全期消費排行三個榜也先算好。失敗只記 log。
    begin
      SpendingRankingsController.warm!
    rescue => e
      Rails.logger.warn "[ImportPaidOrdersJob] spending rankings warm failed: #{e.class} - #{e.message}"
    end

    # perform_now（非 perform_later）：匯入已完全成功並落地之後才呼叫，刷新
    # 失敗只記 log、不 raise，不影響已成功寫入的訂單匯入結果（同
    # lib/tasks/import_paid_orders.rake 與 ImportCustomersJob 的作法）。
    begin
      RefreshLivestreamStatsJob.perform_now
      Rails.logger.info "[ImportPaidOrdersJob] livestream stats refresh done (secondary trigger)"
    rescue => e
      Rails.logger.warn "[ImportPaidOrdersJob] livestream stats refresh failed (secondary trigger): #{e.class} - #{e.message}"
    end

    # 前一天的訂單匯入後，把訂單簡報推到有訂閱的 LINE 群組（同一天只發一次，失敗只記 log）
    sent = OrderBrief::LineDigest.after_import
    Rails.logger.info "[ImportPaidOrdersJob] order brief pushed to #{sent} LINE group(s)"
    sent = CrmReturns::LineDigest.after_import
    Rails.logger.info "[ImportPaidOrdersJob] black/gold returns pushed to #{sent} LINE group(s)"
    sent = SalesDaily::LineDigest.after_import
    Rails.logger.info "[ImportPaidOrdersJob] sales daily pushed to #{sent} LINE group(s)"
  rescue => e
    Rails.logger.error "[ImportPaidOrdersJob] FAILED #{e.class} - #{e.message}"
    Rails.logger.error e.backtrace.first(10).join("\n")
    raise
  ensure
    File.delete(file_path) if file_path && File.exist?(file_path)
  end
end

# frozen_string_literal: true

# 報告中心：所有報告集中在這一頁，分「每日／每週／每月／檔期／區間分析／沒回來名單」分頁（2026-12-02 整合）。
# 每月＝每月營運報表（同 /monthly_reports），新客月報另開頁；檔期＝直播檢討報告（同 /livestream_reports）。
# 選日期按一下就跑常用報告。訂單簡報／銷售日報／SEO 日報／生日名單跟 LINE 發的是同一份，
# 另外有區間報告（時段、客群、付款、產品）和沒回來名單。文字自己複製、表格截圖或複製貼到群組。
# 不經過 LINE，不用推播額度（小幫手免費方案額度用完時也能用）。
# 沒加進任何角色的 page_permissions，限 admin（同 line_bot_groups）。
class OrderBriefsController < ApplicationController
  include MonthlyReportPage

  RANGE_REPORTS = {
    "hours" => ReportCenter::Hours,
    "profile" => ReportCenter::Profile,
    "payments" => ReportCenter::Payments,
    "products" => ReportCenter::Products
  }.freeze
  RANGE_TITLES = { "hours" => "業績時段＋新舊客", "profile" => "客群輪廓", "payments" => "付款方式", "products" => "產品＋組合比例" }.freeze
  TABS = %w[daily weekly monthly event range list].freeze
  WEEKLY_REPORTS = %w[ads_weekly seo_weekly birthdays].freeze
  MAX_RANGE_DAYS = 400 # 區間報告會把訂單載進記憶體，避免選太長把 web 撐爆
  MAX_DAILY_RANGE_DAYS = 31 # 每日報告要載每位買家的完整歷史，長區間請用區間報告

  def show
    @day = parse_date(params[:date]) || Date.current - 1
    default = LineReportResendJob.default_days # 星期一預設五～日，其他天昨天
    @day_from = parse_date(params[:date_from]) || (params[:date].present? ? @day : default.first)
    @from = parse_date(params[:from]) || default.first
    @to = parse_date(params[:to]) || default.last
    @list_from = parse_date(params[:list_from]) || Date.current - 90
    @list_to = parse_date(params[:list_to]) || Date.current - 1
    @tab = tab_for(params[:report])
    @tab = params[:tab] if params[:report].blank? && TABS.include?(params[:tab])
    return if params[:date].blank? && params[:report].blank? # 第一次進來只顯示表單，按按鈕才算（AI 重點要等約 1 分鐘）

    case params[:report]
    when "monthly" then monthly_report
    when "seo" then seo_report
    when "crm_todos" then crm_todos_report
    when "seo_weekly" then seo_weekly_report
    when "ads_weekly" then ads_weekly_report
    when "birthdays" then birthdays_report
    when "unrepurchased" then unrepurchased_report
    when *RANGE_REPORTS.keys then range_report
    else daily_report if valid_range?(@day_from, @day, max: MAX_DAILY_RANGE_DAYS)
    end
  end

  private

  # 跑完留在同一個分頁
  def tab_for(report)
    return "range" if RANGE_REPORTS.key?(report)
    return "weekly" if WEEKLY_REPORTS.include?(report)
    return "monthly" if report == "monthly"

    report == "unrepurchased" ? "list" : "daily"
  end

  def monthly_report
    load_monthly_report
    @result_title = ["每月營運報表", "三年放在一起看，黃底＝該欄三年裡最好的月份（資料到 #{@data_through&.strftime('%Y/%-m/%-d') || '—'}）"]
    @monthly = true
  end

  def daily_report
    days = @day_from..@day
    @report = OrderBrief::Report.new(days)
    @result_title = [params[:report] == "sales" ? "銷售日報" : "訂單簡報", @report.label]

    # 銷售日報自己逐天建 Report，不用這份整段的（省得多載一次全部買家的歷史）
    if params[:report] == "sales"
      digest = SalesDaily::LineDigest.new(days)
      @sales_empty = digest.empty?
      return if @sales_empty

      @sales_summary = digest.summary
      @sales_actions = digest.actions
      @sales = digest.sections
      @sales_charts = digest.charts
      @sales_title = "#{@report.label} 銷售日報"
    else
      return if @report.empty?

      # 有手寫重點（AI 暫停時本機寫好存的）就直接用，不打 API
      @highlights = OrderBrief::Highlights.stored(@report) || (OrderBrief::Highlights.call(@report) if params[:ai] == "1")
      @actions = OrderBrief::Highlights.stored_actions(@report)
      # 匯入後各 sync 自動做的事（重複匯入／新貼負向標籤／名單標已買／未付款）整理成一段，不用再人工另外查
      @auto_checks = begin
        OrderBrief::AutoChecks.new(days).to_text
      rescue => e
        Rails.logger.warn "[OrderBriefs] auto checks failed: #{e.class} - #{e.message}"
        nil
      end
      @parts = OrderBrief::Sections.new(@report).parts
    end
  end

  # SEO 日報是平日早上跑、日期記當天，選「昨天」時要能拿到今天早上那份，所以抓選定日隔天以前最新一份
  def seo_report
    @seo_report = SeoReport.where(status: %w[success partial], report_date: ..(@day + 1)).order(report_date: :desc).first
    @seo_text = Seo::LineDigest.new(@seo_report).message(ai: params[:ai] == "1" && !AiReports.paused?) if @seo_report
    @result_title = ["SEO 日報", md(@seo_report&.report_date || @day)]
  end

  # CRM 今日待辦：選的是訂單日期（12/9 訂單的待辦，隔天早上給 CRM 用）；每天跑訂單簡報時一起寫進 order_brief_notes.crm_todos
  def crm_todos_report
    @crm_todos_text = OrderBriefNote.find_by(report_date: @day)&.crm_todos.presence
    @result_title = ["CRM 今日待辦", "#{md(@day)} 訂單"]
  end

  # Claude SEO 外掛每週報告：週五 seo:daily 自動跑完存 seo_site_audits，這裡只顯示文字給人複製（不用 LINE 額度）
  def seo_weekly_report
    @weekly_audit = SeoSiteAudit.where(site: Seo::SiteAudit::SITE, audited_on: ..(@day + 1)).order(audited_on: :desc).first
    @weekly_text = Seo::SiteAuditDigest.new(@weekly_audit).message if @weekly_audit
    @weekly_advice = @weekly_audit&.insights&.dig("manual_advice").presence
    @result_title = ["Claude SEO 外掛每週報告", md(@weekly_audit&.audited_on || @day)]
  end

  # 廣告週報：結束日往前 7 天跟上一週比；Meta 數字每週由 Claude 填進 ad_weekly_metrics
  def ads_weekly_report
    digest = AdsWeekly::Digest.new(@day)
    @ads_weekly_text = digest.message
    @ads_weekly_label = digest.label
    @result_title = ["廣告週報", digest.label]
  end

  # 生日名單以週為單位：選「昨天」要拿到今天這週（星期一的昨天是上一週）
  def birthdays_report
    week = (@day + 1).beginning_of_week
    @result_title = ["生日名單", range_label(week, week + 6)]
    @sales = CrmBirthdays::LineDigest.new(week).sections
    @sales_title = "#{range_label(week, week + 6)} 生日名單"
  end

  def range_report
    return unless valid_range?(@from, @to)

    @result_title = [RANGE_TITLES.fetch(params[:report]), [range_label(@from, @to), params[:product].to_s.strip.presence].compact.join("｜只看 ")]
    data = ReportCenter::Orders.new(@from..@to, product: params[:product])
    if data.empty?
      @error = "#{range_label(@from, @to)} 沒有符合的已付款訂單（可能還沒匯入）"
    else
      @parts = RANGE_REPORTS.fetch(params[:report]).new(data).parts
    end
  end

  def unrepurchased_report
    return unless valid_range?(@list_from, @list_to)
    return @error = "請輸入產品關鍵字，例如 PDRN" if params[:product_list].to_s.strip.blank?

    @result_title = ["買了沒回來名單", "#{params[:product_list].strip}｜#{range_label(@list_from, @list_to)}"]
    @parts = ReportCenter::Unrepurchased.new(product: params[:product_list], range: @list_from..@list_to,
                                             audience: params[:audience], min_amount: params[:min_amount],
                                             exclude_preorder: params[:exclude_preorder] == "1",
                                             skip_days: params[:skip_days]).parts
  end

  def valid_range?(from, to, max: MAX_RANGE_DAYS)
    @error = "結束日期不能早於開始日期" if from > to
    @error = "一次最多跑 #{max} 天" if (to - from).to_i >= max
    @error.nil?
  end

  def range_label(from, to) = from == to ? md(from) : "#{md(from)}–#{md(to)}"
  def md(date) = "#{date.month}/#{date.day}"

  def parse_date(str)
    Date.parse(str.to_s)
  rescue Date::Error
    nil
  end
end

# Muse 資料：Muse 透過接收網址送進來的每一筆，可依帳號篩選，每頁 50 筆。
class MuseRecordsController < ApplicationController
  PER_PAGE = 50

  def index
    @accounts = MuseAccount.all
    scope = MuseRecord.includes(:muse_account).order(received_at: :desc, id: :desc)
    @account = @accounts.find { |a| a.id == params[:account_id].to_i } if params[:account_id].present?
    scope = scope.where(muse_account_id: @account.id) if @account
    @total = scope.count
    @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @records = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE)
  end

  # 廣告日報／週報：aespa（Muse）每天早上用接收網址送 type「廣告報告」進來，這裡顯示最新一份，可切換日報、週報和以前的報告
  AD_KINDS = %w[日報 週報].freeze

  def ad_reports
    all = MuseRecord.where(record_type: Muse::ImageStore::AD_REPORT).order(received_at: :desc, id: :desc).limit(200).to_a
    @kind = AD_KINDS.include?(params[:kind]) ? params[:kind] : (all.first&.payload&.dig("period_type").presence_in(AD_KINDS) || "週報")
    @list = all.select { |r| r.payload["period_type"] == @kind }
    @report = (@list.find { |r| r.id == params[:report_id].to_i } if params[:report_id].present?) || @list.first
    @counts = AD_KINDS.index_with { |k| all.count { |r| r.payload["period_type"] == k } }
  end

  # Chloe × aespa 今日動態：aespa 每天送 type「工作紀錄」進來（Chloe 交代什麼、查到什麼、結論、客人名單），
  # 名單自動對 CRM 會員、看有沒有吃法表、IG 有沒有聊過；同事處理完打勾（存在 payload 的 crm_done，aespa 重送會保留）
  def worklogs
    all = MuseRecord.where(record_type: MuseRecord::WORKLOG).order(received_at: :desc, id: :desc).limit(300).to_a
    @date_counts = all.group_by(&:worklog_date).transform_values(&:size).sort.reverse.to_h
    picked = (Date.parse(params[:date].to_s) rescue nil)
    @date = @date_counts.key?(picked) ? picked : @date_counts.keys.first
    @logs = all.select { |r| r.worklog_date == @date }
    customers = @logs.flat_map(&:worklog_customers)
    igs = customers.filter_map { |c| c[:ig] }.uniq
    # IG 對不到再用 email 認人（例如不用 IG 的客人）
    @cust_by_key = MuseCustomerNote.resolve(customers)
    ids = @cust_by_key.values.map(&:id).uniq
    @order_stats = ShoplineOrder.where(shopline_customer_id: ids).where.not(order_number: [nil, ""]).group(:shopline_customer_id)
                                .pluck(:shopline_customer_id, Arel.sql("COUNT(DISTINCT order_number)"), Arel.sql("MAX(order_date)"))
                                .to_h { |id, n, last| [id, [n, last&.in_time_zone("Asia/Taipei")&.to_date]] }
    @aespa_notes = MuseCustomerNote.for_customers(ids)
    @progress = WorklogProgress.call(@logs)
    @with_schedule = CustomerEatingSchedule.where(shopline_customer_id: ids).distinct.pluck(:shopline_customer_id).to_set
    @crown = CrownMember.where(shopline_customer_id: ids).where.not(tier: nil).pluck(:shopline_customer_id, :tier).to_h
    @chats = IgChatHistory.call(igs)
  end

  def worklog_done
    record = MuseRecord.where(record_type: MuseRecord::WORKLOG).find(params[:id])
    key = params[:ig].to_s.strip
    done = (record.payload["crm_done"].is_a?(Hash) ? record.payload["crm_done"] : {}).dup
    if params[:done] == "1"
      done[key] = { "by" => current_user&.username, "at" => Time.current.in_time_zone("Asia/Taipei").iso8601 }
    else
      done.delete(key)
    end
    record.update!(payload: record.payload.merge("crm_done" => done))
    redirect_to worklogs_muse_records_path(date: record.worklog_date, anchor: "log-#{record.id}")
  end

  # IG 私訊管理：Muse 送來的 IG 名單（IG會員）＋私訊（IG私訊），同一個 IG 只留最新一筆，對 CRM 會員、看最後訊息後有沒有下單
  STATUS_TABS = [["todo", "待處理"], ["due", "今天要關心"], ["scheduled", "已排關心"], ["replied", "已回覆"], ["bought", "訊息後已下單"]].freeze

  def ig
    @accounts = MuseAccount.all
    @account = @accounts.find { |a| a.id == params[:account_id].to_i } if params[:account_id].present?
    scope = MuseRecord.ig_list.includes(:muse_account)
    scope = scope.where(muse_account_id: @account.id) if @account
    today = Time.current.in_time_zone("Asia/Taipei").to_date

    rows = scope.to_a.map { |r| { record: r, f: r.ig_fields } }
    rows = rows.group_by { |row| [row[:record].muse_account_id, row[:f][:handle] || "record-#{row[:record].id}"] }.map do |_, list|
      latest = list.max_by { |row| [row[:f][:last_message_on] || Date.new(1900), row[:record].received_at] }
      latest.merge(conversations: list.size)
    end

    matches = Muse::IgMemberMatcher.call(rows.map { |row| row[:f][:handle] })
    rows.each do |row|
      f = row[:f]
      m = row[:member] = matches[f[:handle]]
      row[:bought_after] = m && m[:last_order_on] && f[:last_message_on] && m[:last_order_on] >= f[:last_message_on]
      row[:state] = dm_state(f, row[:bought_after], today)
    end

    # 依最後訊息日期分月份，預設看最新一個月；month=all 看全部、none＝沒有日期
    month_of = ->(row) { row[:f][:last_message_on]&.strftime("%Y-%m") || "none" }
    @month_counts = rows.group_by(&month_of).transform_values(&:size).sort_by { |m, _| m == "none" ? "" : m }.reverse.to_h
    @month = if params[:month] == "all" || @month_counts.key?(params[:month]) then params[:month]
             else @month_counts.keys.find { |m| m != "none" } || "all"
             end
    rows = rows.select { |row| month_of.(row) == @month } unless @month == "all"

    @type_counts = rows.group_by { |row| row[:f][:inquiry_type] || "未分類" }.transform_values(&:size)
    @state_counts = rows.group_by { |row| row[:state] }.transform_values(&:size)
    @state_counts["bought"] = rows.count { |row| row[:bought_after] }
    @total = rows.size
    @matched_count = rows.count { |row| row[:member] }
    @type = params[:type].presence
    @state = params[:state].presence
    rows = rows.select { |row| (row[:f][:inquiry_type] || "未分類") == @type } if @type
    rows = rows.select { |row| row[:member] } if params[:member] == "yes"
    rows = rows.reject { |row| row[:member] } if params[:member] == "no"
    rows = rows.select { |row| @state == "bought" ? row[:bought_after] : row[:state] == @state } if @state

    # 最新訊息在最上面（同一天再看 Muse 送進來的時間）
    rows.sort_by! { |row| [-(row[:f][:last_message_on] || Date.new(1900)).jd, -row[:record].received_at.to_f] }
    @filtered = rows.size
    @pages = [(@filtered / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @rows = rows.slice((@page - 1) * PER_PAGE, PER_PAGE) || []
  end

  # IG 成效：產量、每則觸及、貼文帶來的私訊與私訊後訂單、帳號追蹤數（Muse::IgPerformance）
  RANGES = { "7" => 7, "30" => 30, "90" => 90 }.freeze
  PERF_TABS = [["overview", "每日總覽"], ["posts", "貼文／Reels"], ["stories", "限時動態"], ["dms", "私訊與訂單"], ["report", "LINE 日報"]].freeze

  def performance
    @accounts = MuseAccount.all
    with_ig = MuseRecord.where(record_type: Muse::IgPerformance.ig_types).distinct.pluck(:muse_account_id)
    @account = @accounts.find { |a| a.id == params[:account_id].to_i } ||
               @accounts.find { |a| with_ig.include?(a.id) } || @accounts.first
    return redirect_to(muse_accounts_path, alert: "還沒有 Muse 帳號") unless @account

    @ig_accounts = @accounts.select { |a| with_ig.include?(a.id) }
    @range = RANGES.key?(params[:range]) ? params[:range] : "30"
    today = Time.current.in_time_zone("Asia/Taipei").to_date
    # 一把金鑰送多個 IG 時，用 ig 參數切換（預設第一個）
    @ig_handles = Muse::IgPerformance.ig_handles(@account)
    @ig = @ig_handles.size > 1 ? (@ig_handles.find { |h| h == Muse::IgPerformance.norm(params[:ig]) } || @ig_handles.first) : nil
    @perf = Muse::IgPerformance.new(@account, from: today - (RANGES[@range] - 1), to: today, ig: @ig)
    @summary = @perf.summary
    @daily_rows = @perf.daily_rows

    @tab = PERF_TABS.map(&:first).include?(params[:tab]) ? params[:tab] : "overview"
    all_contents = @perf.contents
    @tab_counts = { "posts" => all_contents.count { |c| c[:kind] == "貼文" }, "stories" => all_contents.count { |c| c[:kind] == "限動" }, "dms" => @perf.dms.size }
    contents = all_contents.select { |c| c[:kind] == (@tab == "stories" ? "限動" : "貼文") }
    # 貼文／限動預設只看最新一天，上方日期按鈕可切換；day=all 看全部
    @day_counts = contents.group_by { |c| c[:date] }.transform_values(&:size).sort_by { |d, _| d }.reverse.to_h
    @day = if params[:day] == "all" then "all"
           elsif (d = (Date.parse(params[:day].to_s) rescue nil)) && @day_counts.key?(d) then d
           else @day_counts.keys.first || "all"
           end
    contents = contents.select { |c| c[:date] == @day } unless @day == "all"
    @content_pages = [(contents.size / PER_PAGE.to_f).ceil, 1].max
    @content_page = params[:page].to_i.clamp(1, @content_pages)
    @contents = contents.slice((@content_page - 1) * PER_PAGE, PER_PAGE) || []

    # LINE 日報：預設昨天（Muse 08:30 送前一天的數據）
    @report_days = (0..6).map { |i| today - i }
    @report_day = (Date.parse(params[:day].to_s) rescue nil)
    @report_day = today - 1 unless @report_day && @report_days.include?(@report_day)
    @daily_report = Muse::DailyReport.new(@account, @report_day, ig: @ig).text if @tab == "report"
    @line_groups = LineBotGroup.active.order(:id) if @tab == "report"

    dms = @perf.dms
    @dm_filter = params[:dm].presence
    dms = dms.select { |d| d[:orders].any? } if @dm_filter == "bought"
    dms = dms.select { |d| d[:orders].empty? } if @dm_filter == "not_yet"
    @dm_total = dms.size
    @dm_pages = [(dms.size / PER_PAGE.to_f).ceil, 1].max
    @dm_page = params[:dm_page].to_i.clamp(1, @dm_pages)
    @dms = dms.slice((@dm_page - 1) * PER_PAGE, PER_PAGE) || []
  end

  # LINE 日報手動發送：選一個 LINE 群組／個人聊天室發一份（測試用，不記已發送）
  def send_report
    account = MuseAccount.find(params[:account_id])
    day = Date.parse(params[:day].to_s)
    group = LineBotGroup.active.find(params[:group_id])
    ig = Muse::IgPerformance.norm(params[:ig])
    back = performance_muse_records_path(account_id: account.id, tab: "report", day: day.iso8601, ig: ig)
    return redirect_to(back, alert: "LINE 小幫手還沒設定") unless LineBot::Client.configured?

    texts = LineBot::Client.pack(Muse::DailyReport.new(account, day, ig: ig).sections)
    LineBot::Client.new.push_texts(group.group_id, texts)
    redirect_to back, notice: "已發到「#{group.name}」（#{texts.size} 則）"
  rescue Date::Error, ActiveRecord::RecordNotFound
    redirect_to performance_muse_records_path(tab: "report"), alert: "日期或群組不對"
  rescue LineBot::Client::Error => e
    redirect_to back, alert: "LINE 發送失敗：#{e.message.truncate(120)}"
  end

  def destroy
    record = MuseRecord.find(params[:id])
    record.destroy
    redirect_to muse_records_path(account_id: params[:account_id], page: params[:page]), notice: "已刪除一筆"
  end

  private

  # 待處理：客人最後講話、或 Muse 標待回覆／未回覆；今天要關心：關心日到了；已排關心：關心日在之後；其他＝已回覆
  def dm_state(f, bought_after, today)
    status = f[:status].to_s
    return "todo" if f[:last_from] == "客人" || status.match?(/待回覆|未回覆/)
    return "due" if f[:follow_up_on] && f[:follow_up_on] <= today && !bought_after
    return "scheduled" if f[:follow_up_on] && f[:follow_up_on] > today

    "replied"
  end
end

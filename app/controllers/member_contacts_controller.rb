require 'csv'

class MemberContactsController < ApplicationController
  LEVELS = MemberSegments::LEVELS

  def index
    @stats = build_stats
    @total = @stats.sum { |s| s[:total] }
    @total_email    = @stats.sum { |s| s[:has_email] }
    @total_line     = @stats.sum { |s| s[:has_line] }

    last_run        = ImportRun.where(kind: "customers_report").order(started_at: :desc).first
    last_orders     = ShoplineOrder.maximum(:updated_at)
    @seg = Rails.cache.fetch(["member_segments_v1", Date.current, last_run&.id, last_orders&.to_i], expires_in: 6.hours) do
      s = MemberSegments.new
      { cells: s.cells, monthly: s.monthly, expiring: s.expiring, today: s.today }
    end
    @last_import_at = last_run&.started_at
    @level_changes  = last_run ? MembershipLevelChange.where(import_run: last_run)
                                                       .where("from_level IN (?) OR to_level IN (?)", %w[黑卡 金卡], %w[黑卡 金卡])
                                                       .recent : MembershipLevelChange.none
    @today_stat     = DailyMemberStat.find_or_initialize_by(stat_date: Date.today)
    @yesterday_stat = DailyMemberStat.find_by(stat_date: Date.yesterday)
    @recent_stats   = DailyMemberStat.recent(30).to_a
    @demographic    = Rails.cache.fetch("line_demographic", expires_in: 12.hours) do
      DailyMemberStat.fetch_demographic rescue nil
    end
  end

  def refresh_line
    stat = DailyMemberStat.fetch_and_upsert_line!
    if stat
      redirect_to member_contacts_path, notice: "LINE 數據已更新（好友數：#{stat.line_friends}）"
    else
      redirect_to member_contacts_path, alert: "LINE API 回傳資料尚未就緒，請稍後再試"
    end
  end

  def update_sl
    stat = DailyMemberStat.find_or_initialize_by(stat_date: Date.today)
    stat.assign_attributes(sl_params)
    if stat.save
      redirect_to member_contacts_path, notice: "Shopline 數據已儲存"
    else
      redirect_to member_contacts_path, alert: "儲存失敗：#{stat.errors.full_messages.join(', ')}"
    end
  end

  PER_PAGE = 50

  # 卡別到期預警名單（60 天內到期，依還差多少由少到多）
  def expiring
    w = MemberExpiryWarning.new
    all = w.rows
    @excluded = w.excluded
    @today = w.today
    @window = w.window
    @summary = MemberExpiryWarning::RENEWAL.keys.map do |lv|
      mine = all.select { |r| r.level == lv }
      { level: lv, n: mine.size, reached: mine.count(&:reached?), threshold: MemberExpiryWarning::RENEWAL[lv] }
    end
    @level  = params[:level].presence_in(MemberExpiryWarning::RENEWAL.keys)
    @status = params[:status].presence_in(%w[short reached all]) || "short"
    list = all
    list = list.select { |r| r.level == @level } if @level
    list = list.reject(&:reached?) if @status == "short"
    list = list.select(&:reached?) if @status == "reached"
    @count = list.size
    @pages = [(@count / PER_PAGE.to_f).ceil, 1].max
    @page  = params[:page].to_i.clamp(1, @pages)
    @rows  = list.slice((@page - 1) * PER_PAGE, PER_PAGE) || []
  end

  # 新客第二單名單（首購後第 20–40 天、還沒有第二單，照首購產品分）
  def second_order
    list = SecondOrderList.new
    all = list.rows
    @excluded = list.excluded
    @today = list.today
    @stats = Rails.cache.fetch(["second_order_stats_v1", Date.current, CustomerPurchaseSummary.maximum(:updated_at)&.to_i], expires_in: 6.hours) { list.stats }
    @series_counts = all.group_by(&:series).transform_values(&:size).sort_by { |_, n| -n }
    @series = params[:series].presence_in(@series_counts.map(&:first))
    rows = @series ? all.select { |r| r.series == @series } : all
    @count = rows.size
    @pages = [(@count / PER_PAGE.to_f).ceil, 1].max
    @page  = params[:page].to_i.clamp(1, @pages)
    @rows  = rows.slice((@page - 1) * PER_PAGE, PER_PAGE) || []
  end

  def export
    level = params[:level].presence_in(LEVELS)
    band  = params[:band].presence_in(MemberSegments::BANDS.map { |b| b[:key] })
    pc    = params[:pc].presence_in(%w[2+ 1 0])

    info  = MemberSegments.new.members(level: level, band: band, pc: pc)
    scope = ShoplineCustomer.where.not(shopline_id: nil).where(membership_level: LEVELS)
                            .where("lower(trim(email)) IN (?)", info.keys.presence || [""])

    csv_data = CSV.generate(encoding: "UTF-8") do |csv|
      csv << ["姓名", "卡別", "Email", "Line ID", "手機", "分段", "上次消費日", "已付款訂單數", "累積消費"]
      scope.find_each do |row|
        i = info[row.email.to_s.strip.downcase] || {}
        b = MemberSegments.band(i[:band])
        csv << [row.full_name, row.membership_level, row.email, row.line_id, row.mobile_phone,
                b ? "#{b[:label]}（#{b[:range]}）" : "", i[:last_d], i[:orders], i[:amt]]
      end
    end

    pc_label = { "2+" => "買過2次以上", "1" => "只買1次", "0" => "從沒買過" }[pc]
    suffix = [level, MemberSegments.band(band)&.dig(:label), pc_label].compact.join('_')
    suffix = '全部' if suffix.blank?
    send_data "\xEF\xBB\xBF#{csv_data}",
              filename: "會員聯絡名單_#{suffix}_#{Date.current}.csv",
              type: "text/csv; charset=utf-8"
  end

  private

  def build_stats
    all = ShoplineCustomer.where.not(shopline_id: nil).where(membership_level: LEVELS)
                          .group(:membership_level)
                          .pluck(:membership_level, Arel.sql("COUNT(*)"),
                                 Arel.sql("COUNT(*) FILTER (WHERE COALESCE(email, '') <> '')"),
                                 Arel.sql("COUNT(*) FILTER (WHERE COALESCE(line_id, '') <> '')"))
                          .to_h { |lv, n, e, l| [lv, [n, e, l]] }
    LEVELS.map do |level|
      n, e, l = all[level] || [0, 0, 0]
      { level: level, total: n, has_email: e, has_line: l }
    end
  end

  def sl_params
    params.require(:daily_member_stat).permit(
      :sl_total_members, :sl_purchased_members,
      :line_bound_members, :line_and_sl_members, :unbound_purchased
    )
  end
end

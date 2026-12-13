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

  # IG 名單整理：Muse 送來的 IG 帳號，拆出欄位並對到 CRM 會員
  def ig
    @accounts = MuseAccount.all
    @account = @accounts.find { |a| a.id == params[:account_id].to_i } if params[:account_id].present?
    scope = MuseRecord.ig_list.includes(:muse_account)
    scope = scope.where(muse_account_id: @account.id) if @account
    rows = scope.to_a.map { |r| { record: r, f: r.ig_fields } }

    matches = Muse::IgMemberMatcher.call(rows.map { |row| row[:f][:handle] })
    rows.each { |row| row[:member] = matches[row[:f][:handle]] }

    @type_counts = rows.group_by { |row| row[:f][:inquiry_type] || "未分類" }.transform_values(&:size)
    @total = rows.size
    @matched_count = rows.count { |row| row[:member] }
    @type = params[:type].presence
    rows = rows.select { |row| (row[:f][:inquiry_type] || "未分類") == @type } if @type
    rows = rows.select { |row| row[:member] } if params[:member] == "yes"
    rows = rows.reject { |row| row[:member] } if params[:member] == "no"

    rows.sort_by! { |row| [row[:f][:follow_up_on] || Date.new(9999), -(row[:f][:last_message_on] || Date.new(1900)).jd] }
    @filtered = rows.size
    @pages = [(@filtered / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @rows = rows.slice((@page - 1) * PER_PAGE, PER_PAGE) || []
  end

  def destroy
    record = MuseRecord.find(params[:id])
    record.destroy
    redirect_to muse_records_path(account_id: params[:account_id], page: params[:page]), notice: "已刪除一筆"
  end
end

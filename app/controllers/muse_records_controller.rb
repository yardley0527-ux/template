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

  def destroy
    record = MuseRecord.find(params[:id])
    record.destroy
    redirect_to muse_records_path(account_id: params[:account_id], page: params[:page]), notice: "已刪除一筆"
  end
end

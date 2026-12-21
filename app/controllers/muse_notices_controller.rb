# Muse 公告：發公告給各產品 Muse、看每個 Muse 讀了沒／套用了沒／卡在哪。
# Muse 端用金鑰讀取與回報，見 MuseNoticeFeedController。
class MuseNoticesController < ApplicationController
  PER_PAGE = 50

  def index
    @accounts = MuseAccount.all.to_a
    scope = MuseNotice.order(active: :desc, created_at: :desc)
    @total = scope.count
    @page = [params[:page].to_i, 1].max
    @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @notices = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a
    @acks = MuseNoticeAck.where(muse_notice_id: @notices.map(&:id)).group_by(&:muse_notice_id)
                         .transform_values { |list| list.index_by(&:muse_account_id) }
    @connected = @accounts.select { |a| a.muse_name.present? }
  end

  def create
    ids = params[:target] == "some" ? Array(params[:account_ids]).map(&:to_i).select(&:positive?) : []
    if params[:target] == "some" && ids.empty?
      return redirect_to(muse_notices_path, alert: "選「指定帳號」時至少要勾一個帳號")
    end

    notice = MuseNotice.new(title: params[:title].to_s.strip, body: params[:body].to_s.strip, target_account_ids: ids)
    if notice.save
      redirect_to muse_notices_path(anchor: "notice-#{notice.id}"), notice: "已發布公告：#{notice.title}（Muse 下次讀取時會看到）"
    else
      redirect_to muse_notices_path, alert: "標題和內容都要填"
    end
  end

  # 停用／重新啟用：停用後 Muse 就讀不到這則
  def update
    notice = MuseNotice.find(params[:id])
    notice.update!(active: params[:active] == "1")
    redirect_to muse_notices_path(anchor: "notice-#{notice.id}"), notice: notice.active ? "已重新啟用：#{notice.title}" : "已停用：#{notice.title}"
  end

  def destroy
    notice = MuseNotice.find(params[:id])
    notice.destroy
    redirect_to muse_notices_path, notice: "已刪除公告：#{notice.title}"
  end
end

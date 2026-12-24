# 限動 +1 一鍵發送：列出 24 小時內回覆限動關鍵字（+1）的客人，把模板（多則訊息）一次發給全部人。
# 目前只開 Chloe 的帳號。
class IgBroadcastsController < ApplicationController
  ACCOUNT = "chloechao0527"
  HOUR_OPTIONS = [24, 48, 72].freeze
  PER_PAGE = 50
  TEMPLATE_SLOTS = 3 # 編輯模板時，多給幾格空白可以加新的一則

  before_action :load_template, only: %i[edit_template update_template destroy_template]

  def index
    @configured = IgInbox::Client.account(ACCOUNT).present?
    @templates = IgBroadcastTemplate.where(account_key: ACCOUNT).order(:name)
    @template = @templates.find_by(id: params[:template_id]) || @templates.first
    # 沒指定就用模板自己的關鍵字和來源（切換模板時會跟著換）
    @keyword = params[:keyword].presence || @template&.keyword.presence || "+1"
    @hours = params[:hours].to_i.presence_in(HOUR_OPTIONS) || 24
    @story_only = params.key?(:story_only) ? params[:story_only] != "0" : (@template ? @template.story_only : true)
    @rows = IgBroadcasts::Candidates.new(account_key: ACCOUNT, keywords: @keyword, since: @hours.hours.ago,
                                         story_only: @story_only, template: @template).call
    # 預設只列「可以發」的人；要看已發過／超過 24 小時的切到「全部」。每頁 50 位
    @ready_count = @rows.count(&:ready?)
    @view = params[:view] == "all" ? "all" : "ready"
    list = @view == "all" ? @rows : @rows.select(&:ready?)
    @total_pages = [(list.size / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @total_pages)
    @page_rows = list.slice((@page - 1) * PER_PAGE, PER_PAGE) || []
    @list_size = list.size
    @last_sync = SyncRun.where(source: "ig_inbox").order(:id).last
    @broadcasts = IgBroadcast.where(account_key: ACCOUNT).order(id: :desc).limit(10).includes(:created_by)
  end

  # 立刻從 Meta 重抓 Chloe 最近 25 小時的私訊（含限動回覆）
  def refresh
    result = IgInbox::Sync.call(only: ACCOUNT, since: 25.hours.ago)
    msg = result[:errors].any? ? { alert: "重抓失敗：#{result[:errors].first}" } : { notice: "已重抓最近 25 小時的私訊（#{result[:conversations]} 個對話）" }
    redirect_to ig_broadcasts_path(filter_params), msg
  end

  def create
    template = IgBroadcastTemplate.find_by(id: params[:template_id], account_key: ACCOUNT)
    return redirect_to(ig_broadcasts_path(filter_params), alert: "請先選一個模板") unless template

    rows = IgBroadcasts::Candidates.new(account_key: ACCOUNT, keywords: params[:keyword], since: (params[:hours].to_i.presence_in(HOUR_OPTIONS) || 24).hours.ago,
                                        story_only: params[:story_only] != "0", template: template).call
    chosen = Array(params[:igsids]).map(&:to_s).to_set
    rows = rows.select { |r| r.ready? && chosen.include?(r.igsid) }
    return redirect_to(ig_broadcasts_path(filter_params), alert: "沒有勾選可以發的人") if rows.empty?

    broadcast = IgBroadcast.transaction do
      b = IgBroadcast.create!(account_key: ACCOUNT, ig_broadcast_template: template, template_name: template.name,
                              parts: template.parts, keyword: params[:keyword], created_by: current_user)
      rows.each do |r|
        b.recipients.create!(ig_conversation: r.conversation, igsid: r.igsid, username: r.username,
                             trigger_text: r.message.text.to_s.truncate(200), trigger_at: r.message.sent_at)
      end
      b
    end
    IgBroadcastJob.perform_later(broadcast.id)
    redirect_to ig_broadcast_path(broadcast), notice: "開始發送給 #{rows.size} 位，頁面會自動更新進度"
  end

  def show
    @broadcast = IgBroadcast.find(params[:id])
    @recipients = @broadcast.recipients.order(:id)
    @counts = @broadcast.counts
  end

  # 發送中斷（例如網站重新部署）時，接著發還沒輪到的人
  def resume
    broadcast = IgBroadcast.find(params[:id])
    broadcast.update!(status: "sending", finished_at: nil)
    IgBroadcastJob.perform_later(broadcast.id)
    redirect_to ig_broadcast_path(broadcast), notice: "繼續發送還沒輪到的人"
  end

  # 停止發送：還在等待的人全部改成「已停止」，不會再發；正在發的那一位會發完
  def stop
    broadcast = IgBroadcast.find(params[:id])
    n = broadcast.recipients.where(status: "pending").update_all(status: "stopped", updated_at: Time.current)
    broadcast.update!(status: "done", finished_at: Time.current)
    redirect_to ig_broadcast_path(broadcast), notice: "已停止，#{n} 位沒有發。改好模板後回一鍵發送頁，他們會重新列為可以發"
  end

  # 失敗的人重發（會收到整套訊息；還在 24 小時內才發得出去）
  def retry_failed
    broadcast = IgBroadcast.find(params[:id])
    n = broadcast.recipients.where(status: "failed").update_all(status: "pending", error: nil, updated_at: Time.current)
    broadcast.update!(status: "sending", finished_at: nil)
    IgBroadcastJob.perform_later(broadcast.id)
    redirect_to ig_broadcast_path(broadcast), notice: "重發 #{n} 位失敗的人"
  end

  def new_template
    @template = IgBroadcastTemplate.new(account_key: ACCOUNT, parts: [])
    render :template_form
  end

  def create_template
    @template = IgBroadcastTemplate.new(account_key: ACCOUNT, user: current_user)
    save_template
  end

  # 編輯模板時，在任何一格直接上傳圖片，回傳網址放進那一格
  def upload_template_image
    file = params[:image]
    return render(json: { error: "沒有選圖片" }, status: :unprocessable_entity) if file.blank?
    return render(json: { error: "只能上傳圖片" }, status: :unprocessable_entity) unless file.content_type.to_s.start_with?("image/")

    render json: { url: upload_image(file.path) }
  rescue CloudinaryException => e
    render json: { error: "圖片上傳失敗：#{e.message}" }, status: :unprocessable_entity
  end

  def edit_template
    render :template_form
  end

  def update_template
    save_template
  end

  def destroy_template
    @template.destroy!
    redirect_to ig_broadcasts_path, notice: "已刪除模板「#{@template.name}」"
  end

  private

  def filter_params
    params.permit(:template_id, :keyword, :hours, :story_only, :view).to_h
  end

  def load_template
    @template = IgBroadcastTemplate.find_by!(id: params[:id], account_key: ACCOUNT)
  end

  # 跟 Muse 圖片同一套：有 API 金鑰就簽名上傳，正式站只有 cloud name 時用未簽名 preset
  def upload_image(path)
    config = OrderBrief::ImageHost.config
    if OrderBrief::ImageHost.configured?
      Cloudinary::Uploader.upload(path, folder: "ig_broadcasts", resource_type: "image")["secure_url"]
    else
      Cloudinary::Uploader.unsigned_upload(path, Muse::ImageStore::UNSIGNED_PRESET, cloud_name: config.cloud_name,
                                                                                    folder: "ig_broadcasts", resource_type: "image")["secure_url"]
    end
  end

  def save_template
    parts = IgBroadcastTemplate.parts_from_form(params[:texts])
    Array(params[:images]).compact_blank.each do |file|
      parts << { "type" => "image", "url" => upload_image(file.path) }
    end
    @template.assign_attributes(name: params[:name].to_s.strip, parts: parts,
                                keyword: params[:keyword].to_s.strip.presence, story_only: params[:story_only] != "0")
    if @template.save
      redirect_to ig_broadcasts_path(template_id: @template.id), notice: "模板「#{@template.name}」已儲存（共 #{@template.message_count} 則）"
    else
      flash.now[:alert] = @template.errors.full_messages.join("、")
      render :template_form, status: :unprocessable_entity
    end
  rescue CloudinaryException => e
    flash.now[:alert] = "圖片上傳失敗：#{e.message}"
    render :template_form, status: :unprocessable_entity
  end
end

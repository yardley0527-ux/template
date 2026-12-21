# frozen_string_literal: true

# Muse 讀公告／回報（公開端點，不走登入，用 Muse 金鑰，跟送資料同一把）。
#
#   GET  <網域>/muse/notices            → 這個帳號目前要看的公告（讀取會記「已讀取」時間）
#   POST <網域>/muse/notices/ack        → 回報某則公告的狀態
#        Body：{"notice_id": 3, "status": "applied", "note": "已改成…"}
#        或多筆：{"acks": [{...}, {...}]}／直接 [{...}, {...}]
#        status：received 已收到／applied 已套用／blocked 卡住（中文也收），卡住請在 note 寫原因
#   Header：Authorization: Bearer <Muse 帳號金鑰>
class MuseNoticeFeedController < ActionController::Base
  include MuseTokenAuth
  skip_forgery_protection
  before_action :require_muse_account!

  MAX_ACKS = 50
  NOTE_LIMIT = 2000

  def index
    account = current_muse_account
    notices = MuseNotice.active.for_account(account).order(:created_at).to_a
    now = Time.current
    acks = MuseNoticeAck.where(muse_account: account, muse_notice_id: notices.map(&:id)).index_by(&:muse_notice_id)

    notices.each do |n|
      ack = acks[n.id] || MuseNoticeAck.new(muse_notice: n, muse_account: account, first_read_at: now)
      ack.last_read_at = now
      ack.save!
      acks[n.id] = ack
    end

    render json: {
      ok: true,
      account: account.product_name,
      notices: notices.map do |n|
        a = acks[n.id]
        {
          id: n.id,
          title: n.title,
          body: n.body,
          published_at: n.created_at.in_time_zone("Asia/Taipei").iso8601,
          updated_at: n.updated_at.in_time_zone("Asia/Taipei").iso8601,
          my_status: a.status,
          my_note: a.note,
        }
      end,
      how_to_ack: "處理完請 POST /muse/notices/ack，Body：{\"notice_id\": <id>, \"status\": \"applied|received|blocked\", \"note\": \"做了什麼或卡在哪\"}。my_status 已是 applied 的公告不用再處理（除非 updated_at 比你上次套用晚）。",
    }
  end

  def ack
    account = current_muse_account
    items = extract_items(JSON.parse(request.raw_post.presence || "{}"))
    return render(json: { ok: false, error: "沒有資料：Body 要有 notice_id 和 status" }, status: :unprocessable_entity) if items.empty?
    return render(json: { ok: false, error: "一次最多 #{MAX_ACKS} 筆" }, status: :payload_too_large) if items.size > MAX_ACKS

    visible = MuseNotice.for_account(account).where(id: items.map { |i| i["notice_id"].to_i }).index_by(&:id)
    now = Time.current
    results = items.map do |item|
      id = item["notice_id"].to_i
      status = MuseNoticeAck.normalize_status(item["status"])
      notice = visible[id]
      next { notice_id: id, ok: false, error: "找不到這則公告（或不是給這個帳號的）" } unless notice
      next { notice_id: id, ok: false, error: "status 要是 received／applied／blocked" } unless status

      ack = MuseNoticeAck.find_or_initialize_by(muse_notice: notice, muse_account: account)
      ack.first_read_at ||= now
      ack.last_read_at ||= now
      ack.status = status
      ack.note = item["note"].to_s.strip.first(NOTE_LIMIT).presence
      ack.status_at = now
      ack.save!
      { notice_id: id, ok: true, status: status, label: ack.label }
    end

    render json: { ok: results.all? { |r| r[:ok] }, results: results }, status: results.any? { |r| r[:ok] } ? :ok : :unprocessable_entity
  rescue JSON::ParserError
    render json: { ok: false, error: "Body 不是合法的 JSON" }, status: :bad_request
  end

  private

  def extract_items(data)
    list = data.is_a?(Array) ? data : (data["acks"].is_a?(Array) ? data["acks"] : [data])
    list.select { |i| i.is_a?(Hash) && i.key?("notice_id") }
  end
end

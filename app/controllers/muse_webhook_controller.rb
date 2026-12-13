# frozen_string_literal: true

# Muse 接收網址（公開端點，不走登入）：Muse 每整理好一筆就 POST 過來。
#
# 網址兩種都可以（金鑰在 /muse_accounts 每個帳號那列，一個產品一把）：
#   POST <網域>/muse/webhook/<金鑰>
#   POST <網域>/muse/webhook，Header 帶 Authorization: Bearer <金鑰>（或 X-Muse-Token: <金鑰>）
#   ——金鑰不想放在網址／聊天裡時用這個
# Body：JSON，格式不限，三種都收：
#   一筆：     { "id": "abc", "title": "...", "content": "...", ... }
#   多筆：     { "records": [ {...}, {...} ] }   或直接 [ {...}, {...} ]
# 有 id（或 external_id / record_id / uuid）的話同一筆重送只會更新，不會重複。
# 原始 JSON 整包存起來，之後確定 Muse 的欄位再拆。
class MuseWebhookController < ActionController::Base
  skip_forgery_protection

  MAX_RECORDS = 500

  def create
    account = find_account
    return head :unauthorized unless account

    items = extract_items(JSON.parse(request.raw_post.presence || "{}"))
    return render(json: { ok: false, error: "沒有資料：Body 要是 JSON 物件或陣列" }, status: :unprocessable_entity) if items.empty?
    return render(json: { ok: false, error: "一次最多 #{MAX_RECORDS} 筆" }, status: :payload_too_large) if items.size > MAX_RECORDS

    now = Time.current
    records = MuseRecord.transaction { items.map { |item| MuseRecord.ingest!(account, item, received_at: now) } }
    account.update_columns(last_received_at: now)

    render json: { ok: true, received: records.size, ids: records.map(&:id) }
  rescue JSON::ParserError
    render json: { ok: false, error: "Body 不是正確的 JSON" }, status: :bad_request
  end

  private

  def find_account
    token = request.path_parameters[:token].presence ||
            request.headers["Authorization"].to_s[/\ABearer\s+(\S+)\z/i, 1].presence ||
            request.headers["X-Muse-Token"].presence
    return nil if token.blank? || token.length < 20

    MuseAccount.unscoped.find_by(webhook_token: token)
  end

  def extract_items(data)
    list = case data
           when Array then data
           when Hash then data["records"].is_a?(Array) ? data["records"] : [data]
           else []
           end
    list.select { |i| i.is_a?(Hash) && i.any? }
  end
end

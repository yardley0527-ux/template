# frozen_string_literal: true

# Muse 記公關品（公開端點，不走登入，用 Muse 金鑰）。
#
#   POST <網域>/muse/pr_gifts
#   Header：Authorization: Bearer <Muse 帳號金鑰>
#   Body：
#   {
#     "id": "aespa-20261227-wendy",        # 選填；同一個 id 重送不會重複記
#     "ig_account": "wendy_c_24",           # 必填（或給 order_number）
#     "order_number": "20261226xxxx",       # 選填：要隨哪張單寄
#     "decided": true,                      # true＝老闆已決定送：直接記成正式紀錄，並立刻 LINE 通知物流
#                                           # false（預設）＝建議：放「待確認」，老闆在 CRM 按「確認寄出」才算
#     "items": [{ "product_name": "薑黃", "quantity": 1, "unit": "瓶" }],
#                                           # 或只送一項：直接給 product_name／quantity／unit
#     "kind": "公關品",                     # 選填：公關品（預設）或 皇冠會員贈品
#     "reason": "以前買過薑黃，半年沒回購",  # 選填，200 字內
#     "note": "附手寫卡"                    # 選填，100 字內
#   }
#
# 保護：只有 Muse 帳號頁勾「可記公關品」的金鑰能用；每把金鑰每天最多 DAILY_LIMIT 筆。
class MusePrGiftsController < ActionController::Base
  include MuseTokenAuth
  skip_forgery_protection
  before_action :require_muse_account!
  before_action :require_pr_gift_permission!

  DAILY_LIMIT = 30
  MAX_ITEMS = 10

  def create
    data = JSON.parse(request.raw_post.presence || "{}")
    return bad_request("Body 要是 JSON 物件") unless data.is_a?(Hash)

    items = build_items(data)
    return bad_request("要有 items（或 product_name）") if items.empty?
    return bad_request("一次最多 #{MAX_ITEMS} 項") if items.size > MAX_ITEMS

    external_id = data["id"].to_s.strip.presence&.truncate(100)
    if external_id && (existing = PrGift.where(muse_account: current_muse_account, external_id: external_id).to_a).any?
      return render json: { ok: true, duplicate: true, gifts: existing.map { |g| gift_json(g) } }
    end

    used = PrGift.where(muse_account: current_muse_account).where("created_at >= ?", Time.current.in_time_zone("Asia/Taipei").beginning_of_day).count
    if used + items.size > DAILY_LIMIT
      return render json: { ok: false, error: "今天已記 #{used} 筆，每天最多 #{DAILY_LIMIT} 筆" }, status: :too_many_requests
    end

    customer, ig, error = find_customer(data)
    return render(json: { ok: false, found: false, error: error }, status: :not_found) unless customer

    decided = ActiveModel::Type::Boolean.new.cast(data["decided"]) == true
    kind = PrGift::KINDS.include?(data["kind"]) ? data["kind"] : "公關品"
    gifts = PrGift.transaction do
      items.each_with_index.map do |item, i|
        customer.pr_gifts.create!(
          item.merge(kind: kind, given_on: Date.current,
                     status: decided ? "confirmed" : "pending",
                     source: PrGift::SOURCE_MUSE, muse_account: current_muse_account,
                     external_id: external_id && (items.size > 1 ? "#{external_id}##{i + 1}" : external_id),
                     ig_account: ig, order_number: data["order_number"].to_s.strip.presence&.truncate(50),
                     reason: data["reason"].to_s.strip.presence&.truncate(200),
                     note: data["note"].to_s.strip.presence&.truncate(100),
                     created_by: "Muse #{current_muse_account.muse_name.presence || current_muse_account.product_name}",
                     confirmed_at: decided ? Time.current : nil)
        )
      end
    end
    notified = gifts.sum { |g| PrGifts::ShippingNotice.call(g) }

    render json: { ok: true, status: decided ? "confirmed" : "pending",
                   customer: { name: customer.full_name, level: customer.membership_level.presence || "一般", ig_account: ig },
                   line_groups_notified: notified,
                   gifts: gifts.map { |g| gift_json(g.reload) } }, status: :created
  rescue JSON::ParserError
    bad_request("Body 不是正確的 JSON")
  rescue ActiveRecord::RecordInvalid => e
    render json: { ok: false, error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  private

  def require_pr_gift_permission!
    return if current_muse_account.can_record_pr_gifts?

    render json: { ok: false, error: "這把金鑰沒有開放記公關品，請到 CRM「Muse 帳號管理」勾選「可記公關品」" }, status: :forbidden
  end

  def build_items(data)
    list = data["items"].is_a?(Array) ? data["items"] : [data.slice("product_name", "quantity", "unit")]
    list.select { |i| i.is_a?(Hash) && i["product_name"].to_s.strip.present? }.map do |i|
      name = i["product_name"].to_s.strip.truncate(50)
      unit = PrGift::UNITS.include?(i["unit"]) ? i["unit"] : PrGift.default_unit_for(name)
      { product_name: name, quantity: (i["quantity"].presence || 1).to_i, unit: unit }
    end
  end

  # 有 order_number 而且 CRM 有這張單：用訂單的客人；否則用 IG 對會員（分身取訂單最多的那位，跟查會員一樣）
  def find_customer(data)
    ig = Muse::MemberLookup.normalize(data["ig_account"]) if data["ig_account"].present?
    number = data["order_number"].to_s.strip.presence
    if number && (order = ShoplineOrder.where(order_number: number).where.not(shopline_customer_id: nil).first)
      return [order.shopline_customer, ig || Muse::MemberLookup.normalize(order.shopline_customer.instagram_account), nil]
    end
    return [nil, nil, "要給 ig_account（或 CRM 已匯入的 order_number）"] if ig.blank?

    match = Muse::IgMemberMatcher.call([ig])[ig]
    match ? [match[:customer], ig, nil] : [nil, ig, "CRM 找不到 IG @#{ig} 的會員"]
  end

  def gift_json(g)
    { id: g.id, product_name: g.product_name, quantity: g.quantity, unit: g.unit, kind: g.kind, status: g.status,
      order_number: g.order_number, line_notified: g.line_notified_at.present? }
  end

  def bad_request(message)
    render json: { ok: false, error: message }, status: :bad_request
  end
end

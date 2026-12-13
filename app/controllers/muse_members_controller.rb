# frozen_string_literal: true

# Muse 查會員（公開端點，不走登入，用 Muse 金鑰）：依 IG 帳號回會員資料與卡別。
#
#   GET  <網域>/muse/members?ig_account=wendy_c_24
#   POST <網域>/muse/members/query   Body: {"ig_accounts": ["wendy_c_24", "fish00713"]}（一次最多 200 個）
#   Header：Authorization: Bearer <Muse 帳號金鑰>（任一產品帳號的金鑰都可以）
#
# 欄位與規則見 Muse::MemberLookup；電話／email／備註預設回 null。
class MuseMembersController < ActionController::Base
  include MuseTokenAuth
  skip_forgery_protection
  before_action :require_muse_account!

  MAX_BATCH = 200

  def show
    ig = params[:ig_account].to_s
    return bad_request("缺少 ig_account") if ig.strip.empty?

    result = Muse::MemberLookup.call([ig]).first
    return bad_request(result[:error]) if result[:error]

    if result[:found]
      render json: { ok: true, found: true, member: result.except(:found) }
    else
      render json: { ok: true, found: false }
    end
  end

  def query
    data = JSON.parse(request.raw_post.presence || "{}")
    list = data.is_a?(Hash) ? data["ig_accounts"] : nil
    return bad_request("Body 要有 ig_accounts 陣列") unless list.is_a?(Array) && list.any?
    return bad_request("一次最多 #{MAX_BATCH} 個") if list.size > MAX_BATCH

    render json: { ok: true, results: Muse::MemberLookup.call(list.map(&:to_s)) }
  rescue JSON::ParserError
    bad_request("Body 不是正確的 JSON")
  end

  private

  def bad_request(message)
    render json: { ok: false, error: message }, status: :bad_request
  end
end

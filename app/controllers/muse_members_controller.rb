# frozen_string_literal: true

# Muse 查會員（公開端點，不走登入，用 Muse 金鑰）：依 IG 帳號回會員資料與卡別。
#
#   GET  <網域>/muse/members?ig_account=wendy_c_24
#   POST <網域>/muse/members/query   Body: {"ig_accounts": ["wendy_c_24", "fish00713"]}（一次最多 200 個）
#   Header：Authorization: Bearer <Muse 帳號金鑰>
#
# 三個保護：
#   1. 只有在 Muse 帳號頁勾「可查會員」的金鑰能查，其他金鑰回 403
#   2. 每次查詢記到 muse_member_queries（帳號頁「查詢紀錄」看得到）
#   3. 每把金鑰每天（台灣時間）最多查 MuseMemberQuery::DAILY_LIMIT 個 IG，超過回 429
# 欄位與規則見 Muse::MemberLookup；電話／email／備註預設回 null。
class MuseMembersController < ActionController::Base
  include MuseTokenAuth
  skip_forgery_protection
  before_action :require_muse_account!
  before_action :require_member_query_permission!

  MAX_BATCH = 200

  def show
    ig = params[:ig_account].to_s
    return bad_request("缺少 ig_account") if ig.strip.empty?

    return if over_daily_limit?(1)

    result = Muse::MemberLookup.call([ig], recent_orders: true).first
    return bad_request(result[:error]) if result[:error]

    log_query([ig], [result])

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

    return if over_daily_limit?(list.size)

    results = Muse::MemberLookup.call(list.map(&:to_s))
    log_query(list.map(&:to_s), results)
    render json: { ok: true, results: results }
  rescue JSON::ParserError
    bad_request("Body 不是正確的 JSON")
  end

  private

  def require_member_query_permission!
    return if current_muse_account.can_query_members?

    render json: { ok: false, error: "這把金鑰沒有開放查會員，請到 CRM「Muse 帳號管理」勾選「可查會員」" }, status: :forbidden
  end

  # 超過今天上限就回 429，不查也不記錄
  def over_daily_limit?(count)
    used = MuseMemberQuery.used_today(current_muse_account)
    return false if used + count <= MuseMemberQuery::DAILY_LIMIT

    render json: { ok: false, error: "今天查詢已達上限 #{MuseMemberQuery::DAILY_LIMIT} 個 IG 帳號（已查 #{used} 個），明天再查",
                   used_today: used, daily_limit: MuseMemberQuery::DAILY_LIMIT }, status: :too_many_requests
    true
  end

  def log_query(handles, results)
    MuseMemberQuery.create!(
      muse_account: current_muse_account,
      endpoint: action_name == "query" ? "批次查詢" : "單筆查詢",
      ig_accounts: handles.map { |h| h.to_s.strip.truncate(100) }.first(MAX_BATCH),
      queried_count: handles.size,
      found_count: results.count { |r| r[:found] },
      ip: request.remote_ip,
      created_at: Time.current
    )
  end

  def bad_request(message)
    render json: { ok: false, error: message }, status: :bad_request
  end
end

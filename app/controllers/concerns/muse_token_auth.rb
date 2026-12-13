# Muse 金鑰驗證（webhook 寫入、會員查詢共用）：每個 Muse 帳號一把 webhook_token。
# 金鑰可放網址 /…/<金鑰>、Authorization: Bearer <金鑰>、或 X-Muse-Token。
module MuseTokenAuth
  extend ActiveSupport::Concern

  private

  def current_muse_account
    return @current_muse_account if defined?(@current_muse_account)

    token = request.path_parameters[:token].presence ||
            request.headers["Authorization"].to_s[/\ABearer\s+(\S+)\z/i, 1].presence ||
            request.headers["X-Muse-Token"].presence
    @current_muse_account = token.present? && token.length >= 20 ? MuseAccount.unscoped.find_by(webhook_token: token) : nil
  end

  def require_muse_account!
    render json: { ok: false, error: "金鑰錯誤" }, status: :unauthorized unless current_muse_account
  end
end

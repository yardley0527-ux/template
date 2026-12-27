# Muse 帳號管理：每個產品一個 Muse 帳號，整列可直接編輯後按儲存。
# 非 admin 要在使用者管理勾這頁權限才看得到。
class MuseAccountsController < ApplicationController
  def index
    # 已經填推薦碼的排到最下面，還沒填的在上面方便處理；同一組內照原本順序
    @accounts = MuseAccount.all.to_a.sort_by.with_index { |a, i| [a.referral_code.present? ? 1 : 0, i] }
    @record_counts = MuseRecord.group(:muse_account_id).count
    today = Time.current.in_time_zone("Asia/Taipei")
    @queries_today = MuseMemberQuery.where(created_at: today.beginning_of_day..today.end_of_day)
                                    .group(:muse_account_id).sum(:queried_count)
  end

  PER_PAGE = 50

  # Muse 查會員紀錄：哪把金鑰、幾點、查了哪些 IG、查到幾位會員
  def queries
    @accounts = MuseAccount.all
    @account = @accounts.find { |a| a.id == params[:account_id].to_i } if params[:account_id].present?
    scope = MuseMemberQuery.includes(:muse_account).order(created_at: :desc)
    scope = scope.where(muse_account: @account) if @account
    @total = scope.count
    @page = [params[:page].to_i, 1].max
    @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @queries = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE)
  end

  def create
    account = MuseAccount.create!(product_name: "新產品", position: (MuseAccount.maximum(:position) || 0) + 1)
    redirect_to muse_accounts_path(anchor: "muse-#{account.id}"), notice: "已新增一列，填好後按儲存"
  end

  def update
    account = MuseAccount.find(params[:id])
    if account.update(account_params)
      redirect_to muse_accounts_path(anchor: "muse-#{account.id}"), notice: "已儲存 #{account.product_name}"
    else
      redirect_to muse_accounts_path, alert: account.errors.full_messages.to_sentence
    end
  end

  # 換一把新金鑰：舊接收網址立刻失效（網址外流時用）
  def regenerate_token
    account = MuseAccount.find(params[:id])
    account.regenerate_webhook_token!
    redirect_to muse_accounts_path(anchor: "muse-#{account.id}"), notice: "#{account.product_name} 已換新接收網址，記得到 Muse 更新"
  end

  def destroy
    account = MuseAccount.find(params[:id])
    account.destroy
    redirect_to muse_accounts_path, notice: "已刪除 #{account.product_name}"
  end

  private

  def account_params
    params.require(:muse_account).permit(:product_name, :muse_name, :email, :referral_code, :referral_redeemed, :can_query_members, :can_record_pr_gifts)
  end
end

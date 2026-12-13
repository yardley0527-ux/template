# Muse 帳號管理：14 個產品各一個 Muse 帳號，整列可直接編輯後按儲存。
# 含 iPhone 密碼，非 admin 要在使用者管理勾這頁權限才看得到。
class MuseAccountsController < ApplicationController
  def index
    @accounts = MuseAccount.all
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

  def destroy
    account = MuseAccount.find(params[:id])
    account.destroy
    redirect_to muse_accounts_path, notice: "已刪除 #{account.product_name}"
  end

  private

  def account_params
    params.require(:muse_account).permit(:product_name, :muse_name, :muse_url, :email, :iphone_password)
  end
end

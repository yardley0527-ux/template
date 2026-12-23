class AddReferralCodeToMuseAccounts < ActiveRecord::Migration[7.1]
  def change
    add_column :muse_accounts, :referral_code, :string # Muse App 的推介／邀請代碼
  end
end

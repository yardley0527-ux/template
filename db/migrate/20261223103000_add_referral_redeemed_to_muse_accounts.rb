class AddReferralRedeemedToMuseAccounts < ActiveRecord::Migration[7.1]
  def change
    add_column :muse_accounts, :referral_redeemed, :boolean, default: false, null: false # 推薦碼是否已被兌換滿 3 次
  end
end

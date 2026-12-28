class AddEatingAskedAtToCustomerProfiles < ActiveRecord::Migration[7.1]
  def change
    # 每日訂單明細舊客：同事私訊問過吃法時間（做吃法表要用的問題）的時間；還沒回就不用重問
    add_column :customer_profiles, :eating_asked_at, :datetime
  end
end

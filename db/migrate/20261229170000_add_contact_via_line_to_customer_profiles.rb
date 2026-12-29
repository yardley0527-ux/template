class AddContactViaLineToCustomerProfiles < ActiveRecord::Migration[7.1]
  def change
    # IG 聯絡不到的客人：勾了之後改用官方 LINE 聯絡（皇冠會員頁「最近 IG 私訊」旁的勾選框）
    add_column :customer_profiles, :contact_via_line, :boolean, default: false, null: false
  end
end

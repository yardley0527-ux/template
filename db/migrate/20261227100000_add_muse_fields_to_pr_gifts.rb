class AddMuseFieldsToPrGifts < ActiveRecord::Migration[7.1]
  def change
    add_column :pr_gifts, :status, :string, null: false, default: "confirmed"
    add_column :pr_gifts, :source, :string
    add_reference :pr_gifts, :muse_account, foreign_key: false, index: true
    add_column :pr_gifts, :external_id, :string
    add_column :pr_gifts, :reason, :string
    add_column :pr_gifts, :order_number, :string
    add_column :pr_gifts, :ig_account, :string
    add_column :pr_gifts, :line_notified_at, :datetime
    add_column :pr_gifts, :confirmed_by, :string
    add_column :pr_gifts, :confirmed_at, :datetime
    add_index :pr_gifts, :status
    add_index :pr_gifts, [:muse_account_id, :external_id], unique: true, where: "external_id IS NOT NULL"
    add_column :muse_accounts, :can_record_pr_gifts, :boolean, null: false, default: false
  end
end

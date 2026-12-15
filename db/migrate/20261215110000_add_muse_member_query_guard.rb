# Muse 查會員的三個保護：
# 1. muse_accounts.can_query_members：只有勾選的帳號金鑰可以查會員（預設不勾，先開全能B群）
# 2. muse_member_queries：每次查詢留紀錄（哪把金鑰、幾點、查了哪些 IG、查到幾位會員）
# 3. 每天查詢上限（程式裡算 muse_member_queries 當天加總）
class AddMuseMemberQueryGuard < ActiveRecord::Migration[7.1]
  def up
    add_column :muse_accounts, :can_query_members, :boolean, default: false, null: false

    create_table :muse_member_queries do |t|
      t.references :muse_account, null: false, foreign_key: { on_delete: :cascade }
      t.string :endpoint, null: false
      t.string :ig_accounts, array: true, default: [], null: false
      t.integer :queried_count, null: false, default: 0
      t.integer :found_count, null: false, default: 0
      t.string :ip
      t.datetime :created_at, null: false
    end
    add_index :muse_member_queries, [:muse_account_id, :created_at]

    execute "UPDATE muse_accounts SET can_query_members = TRUE WHERE product_name = '全能B群'"
  end

  def down
    drop_table :muse_member_queries
    remove_column :muse_accounts, :can_query_members
  end
end

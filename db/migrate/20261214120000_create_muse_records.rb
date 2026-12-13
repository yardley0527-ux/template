class CreateMuseRecords < ActiveRecord::Migration[7.1]
  # Muse 接收網址：每個 Muse 帳號一把金鑰（webhook_token），Muse 整理好一筆就 POST 過來存進 muse_records。
  # Muse 送的格式還不固定，所以原始 JSON 全部存 payload，常見欄位另外抽出來方便列表顯示。
  def up
    add_column :muse_accounts, :webhook_token, :string
    add_column :muse_accounts, :last_received_at, :datetime
    add_index :muse_accounts, :webhook_token, unique: true

    klass = Class.new(ActiveRecord::Base) { self.table_name = "muse_accounts" }
    klass.reset_column_information
    klass.find_each { |a| a.update_columns(webhook_token: SecureRandom.hex(20)) }

    create_table :muse_records do |t|
      t.references :muse_account, foreign_key: true, null: false
      t.string :external_id
      t.string :record_type
      t.string :title
      t.text :content
      t.jsonb :payload, null: false, default: {}
      t.datetime :received_at, null: false
      t.timestamps
    end
    add_index :muse_records, [:muse_account_id, :external_id], unique: true, where: "external_id IS NOT NULL"
    add_index :muse_records, :received_at
  end

  def down
    drop_table :muse_records
    remove_index :muse_accounts, :webhook_token
    remove_column :muse_accounts, :last_received_at
    remove_column :muse_accounts, :webhook_token
  end
end

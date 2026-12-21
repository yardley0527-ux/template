class CreateMuseNotices < ActiveRecord::Migration[7.1]
  def change
    # Muse 公告：CRM 發給各產品 Muse 的指令／格式調整；target_account_ids 空陣列＝全部帳號
    create_table :muse_notices do |t|
      t.string :title, null: false
      t.text :body, null: false
      t.integer :target_account_ids, array: true, null: false, default: []
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :muse_notices, :active

    # 各 Muse 對公告的讀取與回報：一個帳號一則公告一列
    create_table :muse_notice_acks do |t|
      t.references :muse_notice, null: false, foreign_key: { on_delete: :cascade }
      t.references :muse_account, null: false, foreign_key: { on_delete: :cascade }
      t.string :status            # received / applied / blocked；只讀過還沒回報是 nil
      t.text :note
      t.datetime :first_read_at
      t.datetime :last_read_at
      t.datetime :status_at
      t.timestamps
    end
    add_index :muse_notice_acks, [:muse_notice_id, :muse_account_id], unique: true
  end
end

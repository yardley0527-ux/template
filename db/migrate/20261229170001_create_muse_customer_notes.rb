class CreateMuseCustomerNotes < ActiveRecord::Migration[7.1]
  def change
    create_table :muse_customer_notes do |t|
      t.references :muse_record, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :shopline_customer_id
      t.string :match_key, null: false   # IG 帳號或 email（名單上用來認人的）
      t.text :note, null: false
      t.string :room
      t.date :noted_on, null: false
      t.datetime :hidden_at               # 同事按「已過時」就不再顯示，aespa 重送也不會再跑出來
      t.string :hidden_by
      t.timestamps
    end
    add_index :muse_customer_notes, :shopline_customer_id
    add_index :muse_customer_notes, [:muse_record_id, :match_key], unique: true
  end
end

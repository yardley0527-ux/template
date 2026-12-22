# 限動 +1 一鍵發送：客人回覆限動（例如 +1）後 24 小時內，從 CRM 把同一套訊息（模板）一次發給所有人。
class CreateIgBroadcasts < ActiveRecord::Migration[7.1]
  def change
    # 同步私訊時記下這則是不是「回覆限動」
    add_column :ig_messages, :story_reply, :boolean, default: false, null: false
    add_column :ig_messages, :story_id, :string

    create_table :ig_broadcast_templates do |t|
      t.string :account_key, null: false
      t.string :name, null: false
      t.jsonb :parts, null: false, default: [] # [{ "type" => "text", "text" => "…" }, { "type" => "image", "url" => "https://…" }]
      t.references :user, foreign_key: true
      t.timestamps
    end

    create_table :ig_broadcasts do |t|
      t.string :account_key, null: false
      t.references :ig_broadcast_template, foreign_key: { on_delete: :nullify }
      t.string :template_name, null: false
      t.jsonb :parts, null: false, default: [] # 發送當下的模板內容（之後改模板不影響紀錄）
      t.string :keyword
      t.string :status, null: false, default: "sending" # sending / done
      t.references :created_by, foreign_key: { to_table: :users }
      t.datetime :finished_at
      t.timestamps
    end

    create_table :ig_broadcast_recipients do |t|
      t.references :ig_broadcast, null: false, foreign_key: { on_delete: :cascade }
      t.references :ig_conversation, foreign_key: { on_delete: :nullify }
      t.string :igsid, null: false
      t.string :username
      t.string :trigger_text
      t.datetime :trigger_at
      t.string :status, null: false, default: "pending" # pending / sent / failed
      t.string :error
      t.datetime :sent_at
      t.timestamps
    end
    add_index :ig_broadcast_recipients, [:ig_broadcast_id, :igsid], unique: true
    add_index :ig_broadcast_recipients, [:igsid, :status]
  end
end

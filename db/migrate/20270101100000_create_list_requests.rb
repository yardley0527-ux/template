# frozen_string_literal: true

# 建名單需求：團隊在 /message_lists/builder 打字描述想要的名單，Mac 排程上的 Claude 撈出草稿，團隊確認後建立名單。
class CreateListRequests < ActiveRecord::Migration[7.1]
  def change
    create_table :list_requests do |t|
      t.references :user, foreign_key: true
      t.text :description, null: false
      t.date :sent_on, null: false
      t.string :target_product, null: false
      t.string :status, null: false, default: "pending" # pending / processing / ready / failed / created / cancelled
      t.text :feedback            # 退回重撈時團隊寫的「哪裡要改」（累積）
      t.text :summary             # Claude 寫的口徑說明、人數、排除原因
      t.jsonb :emails, null: false, default: []
      t.jsonb :segments, null: false, default: {}
      t.text :error
      t.references :message_list, foreign_key: true
      t.datetime :processed_at
      t.timestamps
    end
    add_index :list_requests, :status
  end
end

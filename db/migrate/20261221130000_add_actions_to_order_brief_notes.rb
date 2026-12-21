class AddActionsToOrderBriefNotes < ActiveRecord::Migration[7.1]
  def change
    # 訂單簡報「下一步行動」：每天跑簡報時由本機 Claude Code 手寫（指名客人、名單、產品、時間），格式同 highlights
    add_column :order_brief_notes, :actions, :jsonb, default: [], null: false
  end
end

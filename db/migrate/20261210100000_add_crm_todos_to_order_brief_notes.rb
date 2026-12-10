class AddCrmTodosToOrderBriefNotes < ActiveRecord::Migration[7.1]
  def change
    # CRM 今日待辦：每天跑訂單簡報時由本機 Claude Code 寫好的純文字（可直接複製貼給 CRM 部門），報告中心顯示用
    add_column :order_brief_notes, :crm_todos, :text
  end
end

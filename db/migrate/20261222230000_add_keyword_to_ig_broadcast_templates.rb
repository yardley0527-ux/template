class AddKeywordToIgBroadcastTemplates < ActiveRecord::Migration[7.1]
  def change
    # 每個模板記住自己的觸發關鍵字和來源（只看限動回覆／含一般私訊），切換模板時自動帶入，避免拿 +1 的名單發別的模板
    add_column :ig_broadcast_templates, :keyword, :string
    add_column :ig_broadcast_templates, :story_only, :boolean, default: true, null: false
  end
end

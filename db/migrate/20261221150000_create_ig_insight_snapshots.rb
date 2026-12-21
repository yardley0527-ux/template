class CreateIgInsightSnapshots < ActiveRecord::Migration[7.1]
  def change
    # IG 官方成效數據（Meta Graph API，instagram_manage_insights）：帳號每日、貼文／Reels、限動各一筆，重抓就覆蓋
    create_table :ig_insight_snapshots do |t|
      t.string :account_key, null: false
      t.string :kind, null: false          # account_day / media / story
      t.string :external_id, null: false   # account_day：日期；media/story：IG media id
      t.date :day, null: false             # 台北日期（帳號那天／發布那天）
      t.datetime :posted_at
      t.string :media_type
      t.string :permalink
      t.text :caption
      t.jsonb :metrics, null: false, default: {}
      t.datetime :fetched_at, null: false
      t.timestamps
    end
    add_index :ig_insight_snapshots, [:account_key, :kind, :external_id], unique: true, name: "idx_ig_insight_snapshots_unique"
    add_index :ig_insight_snapshots, [:account_key, :kind, :day]
  end
end

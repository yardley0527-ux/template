class CreateAdDailyMetrics < ActiveRecord::Migration[7.1]
  def change
    # Meta 廣告每日數據（廣告層級，Marketing API insights，MetaAds::DailySync 每天重抓最近 7 天覆蓋）
    create_table :ad_daily_metrics do |t|
      t.date :day, null: false
      t.string :ad_account_id, null: false
      t.string :campaign_id
      t.string :campaign_name
      t.string :adset_name
      t.string :ad_id, null: false
      t.string :ad_name
      t.decimal :spend, precision: 12, scale: 2, null: false, default: 0
      t.integer :impressions, null: false, default: 0
      t.integer :reach, null: false, default: 0
      t.integer :clicks, null: false, default: 0
      t.integer :link_clicks, null: false, default: 0
      t.jsonb :actions, null: false, default: {}
      t.datetime :fetched_at, null: false
      t.timestamps
    end
    add_index :ad_daily_metrics, [:ad_id, :day], unique: true
    add_index :ad_daily_metrics, :day
  end
end

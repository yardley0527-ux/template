# IG 貼文／Reels／限動的成效歷程：每次抓取存一筆（ig_insight_snapshots 只留最新），用來看發布後 1／3／6／24 小時的成長
class CreateIgInsightPoints < ActiveRecord::Migration[7.1]
  def change
    create_table :ig_insight_points do |t|
      t.string :account_key, null: false
      t.string :kind, null: false
      t.string :external_id, null: false
      t.datetime :posted_at
      t.datetime :captured_at, null: false
      t.jsonb :metrics, null: false, default: {}
      t.timestamps
    end
    add_index :ig_insight_points, [:account_key, :external_id, :captured_at], name: "idx_ig_insight_points_media_time"
  end
end

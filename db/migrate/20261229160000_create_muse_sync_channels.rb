class CreateMuseSyncChannels < ActiveRecord::Migration[7.1]
  ROOMS = [
    ["💜CRM｜今日待辦", "daily"], ["Chloe｜未讀訊息", "daily"], ["CRM｜👑皇冠會員專屬", "daily"],
    ["CRM｜💰高價值客戶名單", "as_needed"], ["CRM｜每日破萬客人", "daily"], ["CRM：每日沒破萬客人", "daily"],
    ["CRM-每日升級客人", "daily"], ["Chloe｜廣告受眾", "daily", "廣告報告"], ["Chloe｜限動每日報告", "daily"],
    ["Chloe｜貼文每日報告", "daily"], ["Chloe｜貼文文案企劃", "as_needed"], ["Chloe｜限動討論企劃", "as_needed"],
    ["♻️每日健檢｜@chloechao0527", "daily"], ["♻️每日健檢｜@shengting_official", "daily"],
    ["➡️Shengting｜未讀訊息", "daily"], ["➡️Shengting｜限動報告", "daily"], ["➡️Shengting｜貼文每日報告", "daily"],
    ["✅｜官網優化", "as_needed"], ["SEO流量策略中心", "as_needed"]
  ].freeze
  FEEDS = [["IG 私訊（自動）", "IG私訊"], ["IG 貼文數據（自動）", "IG貼文數據"], ["IG 限動（自動）", "IG限動"], ["IG 帳號每日數據（自動）", "IG帳號每日數據"]].freeze

  def change
    create_table :muse_sync_channels do |t|
      t.string :name, null: false
      t.string :kind, null: false, default: "room"      # room 聊天室／feed 自動資料
      t.string :frequency, null: false, default: "daily" # daily 每天／weekly 每週／as_needed 有事才送
      t.integer :due_hour, null: false, default: 12      # 每天幾點前要送到（台北時間）
      t.string :record_type                              # 也算這個類型（不看聊天室）
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :muse_sync_channels, :name, unique: true

    reversible do |dir|
      dir.up do
        now = Time.current
        rows = ROOMS.each_with_index.map { |(n, f, t), i| { name: n, kind: "room", frequency: f, due_hour: 12, record_type: t, position: i, created_at: now, updated_at: now } }
        rows += FEEDS.each_with_index.map { |(n, t), i| { name: n, kind: "feed", frequency: "daily", due_hour: 12, record_type: t, position: 100 + i, created_at: now, updated_at: now } }
        MuseSyncChannel.insert_all(rows)
      end
    end
  end

  class MuseSyncChannel < ActiveRecord::Base; end
end

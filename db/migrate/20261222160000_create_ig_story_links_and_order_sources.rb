class CreateIgStoryLinksAndOrderSources < ActiveRecord::Migration[7.1]
  def change
    # 每組限動（帳號＋日期）／每張導購卡的專屬連結
    create_table :ig_story_links do |t|
      t.string :account_key, null: false
      t.date :day, null: false
      t.integer :card_index # nil＝整組共用
      t.string :target_url, null: false
      t.string :utm_campaign, null: false
      t.string :utm_content, null: false
      t.references :user
      t.timestamps
    end
    add_index :ig_story_links, [:account_key, :day, :card_index], unique: true

    # GA4 購買事件（transactionId＝SHOPLINE 訂單號）的進站來源，對回 shopline_orders
    create_table :ig_order_sources do |t|
      t.string :order_number, null: false # 不含 #
      t.string :ga_source
      t.string :ga_medium
      t.string :ga_campaign
      t.string :ga_content
      t.decimal :ga_revenue, precision: 12, scale: 2
      t.integer :ga_rows, default: 1, null: false
      t.string :level, null: false # card / set / account / ig / other / unknown
      t.string :account_key
      t.date :day
      t.integer :card_index
      t.datetime :fetched_at, null: false
      t.timestamps
    end
    add_index :ig_order_sources, :order_number, unique: true
    add_index :ig_order_sources, [:account_key, :day]
  end
end

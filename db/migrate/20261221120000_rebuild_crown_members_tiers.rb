# 皇冠分兩級：👑 黃金皇冠（連續 2 個月每月 ≥ $20,000）、💎 鑽石皇冠（連續 2 個月每月 ≥ $30,000）。
# crown_members 改成「曾經拿過皇冠的人都留一列」：tier 是目前等級（取消後為 nil），歷史欄位不會消失。
# 資料由 CrownMemberSync 從訂單重算，重建表不會掉資料。
class RebuildCrownMembersTiers < ActiveRecord::Migration[7.1]
  def up
    drop_table :crown_members
    create_table :crown_members do |t|
      t.references :shopline_customer, null: false, index: { unique: true }
      t.string :tier                       # 目前等級 diamond / gold；取消後 nil
      t.integer :streak                    # 目前等級在這一段的最長連續達標月數（畫面「連續 N 個月」）
      t.date :since_month                  # 目前等級這一段從哪個月開始
      t.string :best_tier, null: false     # 曾經拿過的最高等級
      t.string :gold_months, array: true, default: [], null: false    # 每月 ≥ 2 萬的月份（全歷史）
      t.string :diamond_months, array: true, default: [], null: false # 每月 ≥ 3 萬的月份（全歷史）
      t.integer :gold_longest, default: 0, null: false     # 黃金標準最長連續達標月數
      t.integer :diamond_longest, default: 0, null: false  # 鑽石標準最長連續達標月數
      t.date :gold_last_month              # 最後一次 ≥ 2 萬的月份
      t.date :diamond_last_month           # 最後一次 ≥ 3 萬的月份
      t.string :missed_months, array: true, default: [], null: false  # 目前等級（取消者看黃金）最後達標後未達標的月份，含本月
      t.string :previous_tier              # 上一次變動前的等級
      t.date :tier_changed_on              # 上一次等級變動日
      t.timestamps
    end
    add_index :crown_members, :tier
  end

  def down
    drop_table :crown_members
    create_table :crown_members do |t|
      t.references :shopline_customer, null: false, index: { unique: true }
      t.integer :streak, null: false
      t.string :months, array: true, default: [], null: false
      t.date :since_month, null: false
      t.date :last_month, null: false
      t.decimal :chain_amount, precision: 12, scale: 2, default: 0, null: false
      t.timestamps
    end
    add_index :crown_members, :streak
  end
end

# 皇冠會員：連續 2 個月以上、每月消費滿 $20,000 的客人（CrownMemberSync 每次匯入訂單後重算）；
# 公關品加「類別」，可以記「皇冠會員贈品」
class CreateCrownMembers < ActiveRecord::Migration[7.1]
  def change
    create_table :crown_members do |t|
      t.references :shopline_customer, null: false, index: { unique: true }
      t.integer :streak, null: false            # 這一段裡最長連續達標月數（2＝連續 2 個月、3＝連續 3 個月…）
      t.string :months, array: true, default: [], null: false # 這一段裡達標的月份 YYYY-MM
      t.date :since_month, null: false          # 第一次連續 2 個月達標的那段起始月
      t.date :last_month, null: false           # 最後一個達標月
      t.decimal :chain_amount, precision: 12, scale: 2, default: 0, null: false # 達標月份消費合計
      t.timestamps
    end
    add_index :crown_members, :streak

    add_column :pr_gifts, :kind, :string, default: "公關品", null: false
  end
end

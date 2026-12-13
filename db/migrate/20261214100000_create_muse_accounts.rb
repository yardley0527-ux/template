class CreateMuseAccounts < ActiveRecord::Migration[7.1]
  # Muse 帳號管理（/muse_accounts）：每個產品一個 Muse 帳號，記名字、連結、email、iPhone 密碼
  PRODUCTS = %w[代謝錠 薑黃 全能B群 白藜蘆醇NMN 膠原蛋白 蝦紅素 魚油 清纖粉 私密粉 維DK鈣 穀胱甘肽 益生菌 冰晶番茄 PDRN].freeze

  def up
    create_table :muse_accounts do |t|
      t.string :product_name, null: false
      t.string :muse_name
      t.string :muse_url
      t.string :email
      t.string :iphone_password
      t.integer :position, null: false, default: 0
      t.timestamps
    end

    now = Time.current
    rows = PRODUCTS.each_with_index.map { |name, i| { product_name: name, position: i + 1, created_at: now, updated_at: now } }
    execute_insert(rows)
  end

  def down
    drop_table :muse_accounts
  end

  private

  def execute_insert(rows)
    klass = Class.new(ActiveRecord::Base) { self.table_name = "muse_accounts" }
    klass.reset_column_information
    klass.insert_all(rows)
  end
end

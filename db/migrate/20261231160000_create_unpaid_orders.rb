# 未付款／付款失敗訂單（2027 起匯入訂單檔時自動分流進來，不進 shopline_orders，報表營收不受影響）
# unpaid_orders：一張訂單一列；unpaid_cases：同一個 email 同一天合併成一筆待聯絡（客人常連刷好幾次）；
# unpaid_case_contacts：客服每一次聯絡的紀錄。
class CreateUnpaidOrders < ActiveRecord::Migration[7.1]
  def change
    create_table :unpaid_cases do |t|
      t.string   :email, null: false
      t.date     :case_date, null: false
      t.string   :customer_name
      t.string   :phone
      t.string   :instagram_account
      t.string   :membership_level
      t.bigint   :shopline_customer_id
      t.datetime :first_ordered_at
      t.decimal  :amount, precision: 10, scale: 2
      t.string   :items_summary
      t.string   :payment_methods, array: true, default: []
      t.string   :payment_statuses, array: true, default: []
      t.integer  :attempts, default: 0, null: false
      t.string   :reason
      t.string   :status, null: false, default: "pending"
      t.string   :excluded_reason
      t.boolean  :given_up, null: false, default: false
      t.datetime :contacted_at
      t.bigint   :contacted_by_id
      t.integer  :contact_count, null: false, default: 0
      t.string   :last_contact_result
      t.string   :paid_order_number
      t.datetime :paid_at
      t.boolean  :paid_same_order, null: false, default: false
      t.decimal  :paid_amount, precision: 10, scale: 2
      t.timestamps
      t.index [:email, :case_date], unique: true
      t.index :status
      t.index :case_date
    end

    create_table :unpaid_orders do |t|
      t.string   :order_number, null: false
      t.datetime :ordered_at
      t.date     :order_date
      t.string   :email
      t.string   :customer_name
      t.string   :phone
      t.string   :instagram_account
      t.string   :membership_level
      t.string   :city
      t.string   :payment_status
      t.string   :payment_method
      t.decimal  :total_amount, precision: 10, scale: 2
      t.jsonb    :items, null: false, default: []
      t.bigint   :shopline_customer_id
      t.references :unpaid_case, foreign_key: true
      t.bigint   :import_run_id
      t.timestamps
      t.index :order_number, unique: true
      t.index :email
    end

    create_table :unpaid_case_contacts do |t|
      t.references :unpaid_case, null: false, foreign_key: true
      t.bigint   :user_id
      t.string   :channel
      t.string   :result
      t.text     :note
      t.datetime :contacted_at, null: false
      t.timestamps
    end

    # 頁面權限：CRM 部門（客服聯絡）可看；admin 本來就全部可看。其他部門要開在「使用者管理」勾。
    reversible do |dir|
      dir.up do
        execute <<~SQL
          INSERT INTO page_permissions (role_id, controller_name, created_at, updated_at)
          SELECT id, 'unpaid_orders', NOW(), NOW() FROM roles WHERE key = 'crm'
          ON CONFLICT DO NOTHING
        SQL
      end
      dir.down { execute "DELETE FROM page_permissions WHERE controller_name = 'unpaid_orders'" }
    end
  end
end

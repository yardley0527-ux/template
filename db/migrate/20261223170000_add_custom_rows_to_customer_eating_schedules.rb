class AddCustomRowsToCustomerEatingSchedules < ActiveRecord::Migration[7.1]
  def change
    add_column :customer_eating_schedules, :rows, :jsonb, null: false, default: []
    add_column :customer_eating_schedules, :tips, :text
  end
end

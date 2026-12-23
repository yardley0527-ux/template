class CreateCustomerEatingSchedules < ActiveRecord::Migration[7.1]
  def change
    create_table :customer_eating_schedules do |t|
      t.bigint :shopline_customer_id, null: false
      t.integer :meals_per_day, null: false, default: 3
      t.jsonb :times, null: false, default: {}
      t.boolean :exercise, null: false, default: false
      t.jsonb :items, null: false, default: []
      t.text :note
      t.bigint :updated_by_id
      t.timestamps
    end
    add_index :customer_eating_schedules, :shopline_customer_id, unique: true
  end
end

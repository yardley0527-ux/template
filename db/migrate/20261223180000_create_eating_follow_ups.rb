class CreateEatingFollowUps < ActiveRecord::Migration[7.1]
  def change
    create_table :eating_follow_ups do |t|
      t.bigint :shopline_customer_id, null: false
      t.string :product_key, null: false
      t.text :usage_note
      t.text :next_step
      t.date :next_on
      t.text :gift_note
      t.string :restock_status
      t.bigint :user_id
      t.timestamps
    end
    add_index :eating_follow_ups, [:shopline_customer_id, :product_key, :created_at], name: "index_eating_follow_ups_on_customer_product"
    add_index :eating_follow_ups, :next_on
  end
end

class CreateChloeHandoffs < ActiveRecord::Migration[7.1]
  def change
    create_table :chloe_handoffs do |t|
      t.bigint :shopline_customer_id, null: false
      t.string :reason, null: false
      t.text :note
      t.bigint :user_id
      t.timestamps
    end
    add_index :chloe_handoffs, [:shopline_customer_id, :created_at]
  end
end

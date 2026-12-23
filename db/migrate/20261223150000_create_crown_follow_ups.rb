class CreateCrownFollowUps < ActiveRecord::Migration[7.1]
  def change
    create_table :crown_follow_ups do |t|
      t.bigint :shopline_customer_id, null: false
      t.bigint :user_id
      t.string :situation, null: false
      t.text :reply
      t.text :next_step
      t.date :next_follow_up_on
      t.timestamps
    end
    add_index :crown_follow_ups, [:shopline_customer_id, :created_at]
    add_index :crown_follow_ups, :next_follow_up_on
  end
end

class CreateReportCaches < ActiveRecord::Migration[7.1]
  def change
    create_table :report_caches do |t|
      t.string :name, null: false
      t.string :stamp, null: false
      t.binary :payload, null: false
      t.datetime :computed_at, null: false
      t.timestamps
    end
    add_index :report_caches, :name, unique: true
  end
end

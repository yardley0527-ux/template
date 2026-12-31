class CreateMonthlyReportNotes < ActiveRecord::Migration[7.1]
  def change
    create_table :monthly_report_notes do |t|
      t.date :report_month, null: false
      t.jsonb :sections, null: false, default: {}
      t.date :data_through
      t.timestamps
    end
    add_index :monthly_report_notes, :report_month, unique: true
  end
end

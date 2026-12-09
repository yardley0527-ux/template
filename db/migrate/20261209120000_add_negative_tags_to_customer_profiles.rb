class AddNegativeTagsToCustomerProfiles < ActiveRecord::Migration[7.1]
  def change
    add_column :customer_profiles, :negative_tags, :string, array: true, default: [], null: false
  end
end

# 冰晶番茄 → 冰晶蕃茄：Shopline 品名寫「蕃」，訂單資料 12/15 已統一成「蕃」，
# CRM 的產品名稱、選項、標籤一起改成「蕃」。比對訂單時兩種寫法都抓（舊檔重匯可能帶回「番」）。
class UnifyIcedTomatoLabel < ActiveRecord::Migration[7.1]
  OLD = "冰晶番茄"
  NEW = "冰晶蕃茄"

  def up
    execute <<~SQL
      UPDATE crm_products
         SET label = '#{NEW}',
             regex_pattern = '冰晶[番蕃]茄(\\d+)',
             sql_pattern = '(product_name LIKE ''%#{NEW}%'' OR product_name LIKE ''%#{OLD}%'')',
             updated_at = now()
       WHERE key = 'iced_tomato'
    SQL

    %w[shengting_product_tags product_tags tracked_products].each do |col|
      execute <<~SQL
        UPDATE customer_profiles
           SET #{col} = CASE WHEN '#{NEW}' = ANY(#{col})
                             THEN array_remove(#{col}, '#{OLD}')
                             ELSE array_replace(#{col}, '#{OLD}', '#{NEW}') END,
               updated_at = now()
         WHERE '#{OLD}' = ANY(#{col})
      SQL
    end

    execute "UPDATE message_templates SET subcategory = replace(subcategory, '#{OLD}', '#{NEW}'), updated_at = now() WHERE subcategory LIKE '%#{OLD}%'"
    execute "UPDATE pr_gifts SET product_name = replace(product_name, '#{OLD}', '#{NEW}'), updated_at = now() WHERE product_name LIKE '%#{OLD}%'"
    execute "UPDATE muse_accounts SET product_name = replace(product_name, '#{OLD}', '#{NEW}'), updated_at = now() WHERE product_name LIKE '%#{OLD}%'"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end

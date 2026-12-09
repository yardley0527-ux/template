# frozen_string_literal: true

namespace :negative_tags do
  desc "購物金高依賴客人自動貼負向標籤（匯入訂單後會自動跑；DRY_RUN=1 只列出不寫入）"
  task sync: :environment do
    result = NegativeTagSync.call(dry_run: ENV["DRY_RUN"] == "1")
    result[:matched].sort_by { |f| f[:ordered_on] }.each do |f|
      puts [f[:name], f[:email], f[:ordered_on], "上次 #{f[:previous_on] || '無'}", "實付 #{f[:paid]}／#{f[:gross]}", "#{(f[:share] * 100).round}%"].join(" | ")
    end
    puts "符合 #{result[:matched].size} 人，新貼標 #{result[:added].size} 人 #{result[:added].join('、')}，從未傳名單移除 #{result[:lists_removed]}"
  end
end

namespace :crown do
  desc "重算皇冠會員（連續 2 個月每月消費滿 $20,000）"
  task sync: :environment do
    r = CrownMemberSync.call
    puts "皇冠會員 #{r[:active]} 人（新增 #{r[:added].size}、拿掉 #{r[:removed].size}）"
  end
end

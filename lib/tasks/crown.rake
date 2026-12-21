namespace :crown do
  desc "重算皇冠會員（💎 鑽石：連續 2 個月每月滿 3 萬；👑 黃金：連續 2 個月每月滿 2 萬）"
  task sync: :environment do
    r = CrownMemberSync.call
    puts "💎 鑽石 #{r[:diamond]}、👑 黃金 #{r[:gold]}、已取消 #{r[:lapsed]}（本次變動 #{r[:changes].size}）"
  end
end

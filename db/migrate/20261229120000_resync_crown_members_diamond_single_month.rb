# 皇冠新規則：一個月滿 $60,000 也算鑽石，部署時重算一次（之後每次匯入訂單都會重算）
class ResyncCrownMembersDiamondSingleMonth < ActiveRecord::Migration[7.1]
  def up
    CrownMemberSync.call
  end

  def down; end
end

# Muse 每次查會員留一筆：哪把金鑰、幾點、查了哪些 IG、查到幾位會員。
class MuseMemberQuery < ApplicationRecord
  belongs_to :muse_account

  DAILY_LIMIT = 300 # 每把金鑰每天（台灣時間）最多查幾個 IG 帳號

  # 這把金鑰今天已經查了幾個 IG 帳號
  def self.used_today(account, now: Time.current)
    day = now.in_time_zone("Asia/Taipei")
    where(muse_account: account, created_at: day.beginning_of_day..day.end_of_day).sum(:queried_count)
  end
end

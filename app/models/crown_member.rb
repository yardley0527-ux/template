# frozen_string_literal: true

# 皇冠會員（CrownMemberSync 重算，不要手動改）。規則：
#   上榜：連續 2 個月、每月消費（已付款訂單，同一張訂單取 MAX(total_amount)，台灣時間月份）都 ≥ $20,000
#   保留：之後只要不是連續 2 個整月沒達標，就繼續保留
#   拿掉：最後一個達標月之後，連續 2 個整月都沒達標
# streak＝這段期間最長連續達標月數，畫面上顯示「👑 連續 N 個月」
class CrownMember < ApplicationRecord
  THRESHOLD = 20_000
  MIN_STREAK = 2
  GRACE_MONTHS = 2

  belongs_to :shopline_customer

  def label = "👑 連續 #{streak} 個月"

  def tooltip
    "皇冠會員：#{months.join('、')} 每月消費滿 $20,000" \
      "（最後達標 #{last_month.strftime('%Y-%m')}，連續 #{GRACE_MONTHS} 個整月沒達標就拿掉）"
  end
end

# frozen_string_literal: true

# 皇冠會員「今天要跟進」名單與「今天已處理」人數（皇冠會員頁、給 aespa 的皇冠跟進日報共用）
#   今天要跟進：最新一筆跟進紀錄的下次跟進日已到；吃法表某一款的下次回訪日已到；或從沒跟進過、本月沒達標就會掉級
#   今天已處理：今天有人記過跟進或回訪紀錄、而且已經不在今天清單上的皇冠會員
class CrownTodayQueue
  TZ = "Asia/Taipei"

  attr_reader :today

  def initialize(today)
    @today = today
  end

  def urgent = CrownMember.current.where("cardinality(missed_months) >= ?", CrownMember::GRACE_MONTHS)

  def queue
    @queue ||= begin
      due_ids = CrownFollowUp.latest_per_customer.where("next_follow_up_on <= ?", today).select(:shopline_customer_id)
      eating_due = EatingFollowUp.latest_per_product.where("next_on <= ?", today).select(:shopline_customer_id)
      CrownMember.current.where(shopline_customer_id: due_ids)
                 .or(CrownMember.current.where(shopline_customer_id: eating_due))
                 .or(CrownMember.current.where(id: urgent.select(:id))
                                .where.not(shopline_customer_id: CrownFollowUp.select(:shopline_customer_id)))
    end
  end

  def day_range = today.in_time_zone(TZ).all_day

  def done_count
    touched = CrownMember.current.where(shopline_customer_id: CrownFollowUp.where(created_at: day_range).select(:shopline_customer_id))
                         .or(CrownMember.current.where(shopline_customer_id: EatingFollowUp.where(created_at: day_range).select(:shopline_customer_id)))
    touched.where.not(id: queue.select(:id)).count
  end
end

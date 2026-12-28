# frozen_string_literal: true

# 每日訂單明細「舊客」分頁：每位客人現在該怎麼維護（SOP 步驟二）。
# 同事自己看不出她是不是皇冠會員、有沒有人維護過，這裡直接告訴他：
#   皇冠會員     → 步驟一處理，這裡跳過
#   還沒維護     → 沒有客製吃法表，要做
#   回訪日到了   → 有吃法表，某一款的下次回訪日到了，問候關心
#   已維護       → 有吃法表、回訪日還沒到，先不要打擾
class OldCustomerMaintenance
  Status = Struct.new(:key, :label, :hint, :next_on, keyword_init: true)

  def self.call(customer_ids, today) = new(customer_ids, today).call

  def initialize(customer_ids, today)
    @ids = customer_ids.compact.uniq
    @today = today
  end

  def call
    return {} if @ids.empty?

    crown = CrownMember.current.where(shopline_customer_id: @ids).pluck(:shopline_customer_id, :tier).to_h
    schedules = CustomerEatingSchedule.where(shopline_customer_id: @ids).pluck(:shopline_customer_id).to_set
    next_on = EatingFollowUp.latest_per_product.where(shopline_customer_id: @ids).where.not(next_on: nil)
                            .group_by(&:shopline_customer_id).transform_values { |fs| fs.map(&:next_on).min }

    @ids.to_h do |id|
      [id, status_for(id, crown[id], schedules.include?(id), next_on[id])]
    end
  end

  private

  def status_for(id, tier, has_schedule, due_on)
    if tier
      Status.new(key: "crown", label: "#{CrownMember.tier_name(tier)}會員",
                 hint: "在「皇冠會員 → 今天要跟進」處理，這裡跳過")
    elsif !has_schedule
      Status.new(key: "todo", label: "⚠️ 還沒維護", hint: "還沒有客製吃法表，要維護：私訊問吃法表的問題，做一張吃法表")
    elsif due_on && due_on <= @today
      Status.new(key: "due", label: "⏰ 回訪日到了", hint: "#{due_on.strftime('%-m/%-d')} 該回訪：問候關心，記一筆回訪紀錄", next_on: due_on)
    elsif due_on
      Status.new(key: "done", label: "✅ 已維護", hint: "下次回訪 #{due_on.strftime('%-m/%-d')}，先不要打擾", next_on: due_on)
    else
      Status.new(key: "done", label: "✅ 已維護", hint: "已有吃法表、沒排回訪日，先不要打擾；這次買了新產品就更新吃法表")
    end
  end
end

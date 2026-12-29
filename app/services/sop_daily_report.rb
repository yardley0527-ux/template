# frozen_string_literal: true

# 給 aespa 的每日維護回報：照 SOP 四個步驟，同事今天做了什麼、還剩什麼。
#   步驟一：皇冠、黃金會員一位一位清空（皇冠會員 → 今天要跟進）
#   步驟二：黑卡、金卡舊客維護（每日訂單明細 → 舊客；回訪日到了（非皇冠））
#   步驟三：破萬客人做客製吃法表（每日訂單明細 → 破萬還沒做吃法表）
#   步驟四：剛回購的新客做客製吃法表（每日訂單明細 → 剛回購的新客）
# 步驟二～四看的訂單日期跟每日訂單明細預設一樣：前一天。
class SopDailyReport
  TZ = "Asia/Taipei"

  def self.call(today) = new(today).call

  def initialize(today)
    @today = today
    @order_day = today - 1
    @day = today.in_time_zone(TZ).all_day
  end

  def call
    [step1, step2, step3, step4]
  end

  private

  def name(c) = c.full_name.presence || c.email

  def on_day?(t) = t && @day.cover?(t)

  def step1
    q = CrownTodayQueue.new(@today)
    fus = CrownFollowUp.where(created_at: @day).where(shopline_customer_id: CrownMember.current.select(:shopline_customer_id)).to_a
    remaining = q.queue.count
    {
      step: 1, title: "皇冠、黃金會員一位一位清空", where: "皇冠會員 → 今天要跟進",
      status: remaining.zero? ? "完成" : "還剩 #{remaining} 位",
      processed: fus.map(&:shopline_customer_id).uniq.size, remaining: remaining,
      by_situation: fus.group_by { |f| CrownFollowUp::SITUATIONS[f.situation] || f.situation }.transform_values(&:size)
    }
  end

  def step2
    ids = ShoplineOrder.joins("JOIN shopline_customers sc ON sc.id = shopline_orders.shopline_customer_id")
                       .where(payment_status: "已付款", order_date: @order_day.all_day)
                       .where("sc.membership_level IN (?)", %w[黑卡 金卡]).distinct.pluck(:shopline_customer_id)
    status = OldCustomerMaintenance.call(ids, @today)
    customers = ShoplineCustomer.where(id: ids).index_by(&:id)
    work = status.reject { |_, s| s.key == "crown" }
    did = did_today(work.keys)
    revisit_left = RevisitDueCustomers.call(@today)
    revisit_done = EatingFollowUp.where(created_at: @day).where.not(shopline_customer_id: CrownMember.current.select(:shopline_customer_id))
                                 .distinct.count(:shopline_customer_id)
    todo = work.select { |id, s| %w[todo update due].include?(s.key) && !did[id] }
    {
      step: 2, title: "黑卡、金卡舊客維護", where: "每日訂單明細 → 舊客（#{@order_day.strftime('%-m/%-d')} 的訂單）、回訪日到了（非皇冠）",
      status: todo.empty? && revisit_left.empty? ? "完成" : "還有 #{todo.size + revisit_left.size} 位要處理",
      customers: work.size, crown_skipped: status.size - work.size,
      by_status: work.values.group_by(&:label).transform_values(&:size),
      done_today: did.map { |id, how| { name: name(customers[id]), how: how } },
      still_todo: todo.map { |id, s| { name: name(customers[id]), status: s.label } },
      revisit_due: { done_today: revisit_done, remaining: revisit_left.size, remaining_names: revisit_left.map { |r| name(r.customer) } }
    }
  end

  def step3
    left = HighSpenderNoSchedule.call(@order_day, @order_day)
    asked = CustomerProfile.where(shopline_customer_id: left.map { |r| r.customer.id }).where.not(eating_asked_at: nil)
                           .pluck(:shopline_customer_id, :eating_asked_at).to_h
    made = big_customers_with_schedule_made_today
    not_contacted = left.reject { |r| asked[r.customer.id] }
    {
      step: 3, title: "破萬客人做客製吃法表", where: "每日訂單明細 → 破萬還沒做吃法表（#{@order_day.strftime('%-m/%-d')} 的訂單）",
      status: not_contacted.empty? ? "都傳過訊息了" : "還有 #{not_contacted.size} 位沒傳訊息",
      without_schedule: left.size,
      messaged_waiting_reply: left.select { |r| asked[r.customer.id] }.map { |r| { name: name(r.customer), asked_on: asked[r.customer.id].in_time_zone(TZ).to_date.iso8601, first_time: r.first_time } },
      not_contacted: not_contacted.map { |r| { name: name(r.customer), amount: r.amount, first_time: r.first_time } },
      schedule_made_today: made
    }
  end

  def step4
    rows = NewRepeatCustomers.call(@order_day, @order_day)
    without = rows.reject(&:eating_schedule)
    {
      step: 4, title: "剛回購的新客做客製吃法表", where: "每日訂單明細 → 剛回購的新客（#{@order_day.strftime('%-m/%-d')} 的訂單）",
      status: rows.empty? ? "今天沒有名單" : (without.empty? ? "完成" : "還有 #{without.size} 位沒做吃法表"),
      customers: rows.size,
      schedule_made_today: rows.select { |r| r.eating_schedule && on_day?(r.eating_schedule.updated_at) }.map { |r| name(r.customer) },
      without_schedule: without.map { |r| name(r.customer) }
    }
  end

  # 今天在 CRM 做了什麼：{ customer_id => "已詢問吃法時間" / "做好／更新了吃法表" / "記了回訪紀錄" }
  def did_today(ids)
    return {} if ids.empty?

    out = {}
    CustomerProfile.where(shopline_customer_id: ids, eating_asked_at: @day).pluck(:shopline_customer_id).each { |id| out[id] = "已詢問吃法時間" }
    EatingFollowUp.where(shopline_customer_id: ids, created_at: @day).distinct.pluck(:shopline_customer_id).each { |id| out[id] = "記了回訪紀錄" }
    CustomerEatingSchedule.where(shopline_customer_id: ids, updated_at: @day).pluck(:shopline_customer_id).each { |id| out[id] = "做好／更新了吃法表" }
    out
  end

  def big_customers_with_schedule_made_today
    ids = ShoplineOrder.where(payment_status: "已付款", order_date: @order_day.all_day).where.not(order_number: [nil, ""])
                       .group(:shopline_customer_id, :order_number).having("MAX(total_amount) >= ?", HighSpenderNoSchedule::MIN_AMOUNT)
                       .pluck(:shopline_customer_id).uniq
    CustomerEatingSchedule.where(shopline_customer_id: ids, created_at: @day).includes(:shopline_customer).map { |s| name(s.shopline_customer) }
  end
end

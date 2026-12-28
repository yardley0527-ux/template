# frozen_string_literal: true

# 每日訂單明細「舊客」分頁：每位黑卡、金卡客人現在該怎麼維護（SOP 步驟二）。
# 同事自己看不出她是不是皇冠會員、有沒有人維護過，這裡直接告訴他：
#   皇冠會員       → 步驟一處理，這裡跳過
#   還沒維護       → 沒有客製吃法表、也還沒問過吃法時間，要私訊問
#   已詢問吃法時間 → 問過了、她還沒回，先不要重問；2 個上班日沒回再補問一次
#   吃法表要更新   → 有吃法表，但做表之後買了表上沒有的產品
#   回訪日到了     → 有吃法表，某一款的下次回訪日到了，問候關心
#   已維護         → 有吃法表、回訪日還沒到，先不要打擾
class OldCustomerMaintenance
  Status = Struct.new(:key, :label, :hint, :next_on, :can_mark_asked, keyword_init: true)
  ASK_AGAIN_AFTER = 2 # 上班日

  def self.call(customer_ids, today) = new(customer_ids, today).call

  def initialize(customer_ids, today)
    @ids = customer_ids.compact.uniq
    @today = today
  end

  def call
    return {} if @ids.empty?

    crown = CrownMember.current.where(shopline_customer_id: @ids).pluck(:shopline_customer_id, :tier).to_h
    schedules = CustomerEatingSchedule.where(shopline_customer_id: @ids).index_by(&:shopline_customer_id)
    asked = CustomerProfile.where(shopline_customer_id: @ids).where.not(eating_asked_at: nil)
                           .pluck(:shopline_customer_id, :eating_asked_at).to_h
    next_on = EatingFollowUp.latest_per_product.where(shopline_customer_id: @ids).where.not(next_on: nil)
                            .group_by(&:shopline_customer_id).transform_values { |fs| fs.map(&:next_on).min }
    missing = missing_products(schedules.values)

    @ids.to_h do |id|
      [id, status_for(crown[id], schedules[id], asked[id], next_on[id], missing[id])]
    end
  end

  private

  def status_for(tier, schedule, asked_at, due_on, missing)
    if tier
      Status.new(key: "crown", label: "#{CrownMember.tier_name(tier)}會員",
                 hint: "在「皇冠會員 → 今天要跟進」處理，這裡跳過")
    elsif !schedule && asked_at
      asked_on = asked_at.in_time_zone("Asia/Taipei").to_date
      again = add_workdays(asked_on, ASK_AGAIN_AFTER)
      hint = if @today >= again
               "#{asked_on.strftime('%-m/%-d')} 問過、還沒回：補傳一則短的關心再問一次；她回了就做吃法表"
             else
               "#{asked_on.strftime('%-m/%-d')} 問過，等她回覆再做吃法表；#{again.strftime('%-m/%-d')} 還沒回再補問"
             end
      Status.new(key: "asked", label: "💬 已詢問吃法時間", hint: hint)
    elsif !schedule
      Status.new(key: "todo", label: "⚠️ 還沒維護", can_mark_asked: true,
                 hint: "還沒有客製吃法表：私訊問吃法時間，傳完按「已詢問吃法時間」")
    elsif missing.present?
      Status.new(key: "update", label: "🔄 吃法表要更新",
                 hint: "做表之後買了 #{missing.join('、')}，表上還沒有：打開吃法表在②勾進去、儲存，再傳給她")
    elsif due_on && due_on <= @today
      Status.new(key: "due", label: "⏰ 回訪日到了", hint: "#{due_on.strftime('%-m/%-d')} 該回訪：問候關心，記一筆回訪紀錄", next_on: due_on)
    elsif due_on
      Status.new(key: "done", label: "✅ 已維護", hint: "吃法表是最新的，下次回訪 #{due_on.strftime('%-m/%-d')}，先不要打擾", next_on: due_on)
    else
      Status.new(key: "done", label: "✅ 已維護", hint: "吃法表是最新的、沒排回訪日，先不要打擾")
    end
  end

  # 做表（最後一次儲存）之後買的產品裡，吃法表上沒有的那幾款
  def missing_products(schedules)
    return {} if schedules.empty?

    matchers = CrmProduct.substring_matchers(keys: EatingSchedulePlan::RULES.keys)
    orders = ShoplineOrder.where(shopline_customer_id: schedules.map(&:shopline_customer_id), payment_status: "已付款")
                          .pluck(:shopline_customer_id, :order_date, :product_name)
                          .group_by(&:first)
    schedules.to_h do |s|
      keys = Array(orders[s.shopline_customer_id]).select { |_, at, name| name && at && at > s.updated_at }
                                                   .flat_map { |_, _, name| matchers.select { |_, subs| subs.any? { |x| name.include?(x) } }.keys }
                                                   .uniq - s.item_keys
      [s.shopline_customer_id, keys.map { |k| EatingSchedulePlan::RULES.dig(k, :label) || k }]
    end
  end

  def add_workdays(date, n)
    d = date
    n.times { d += 1; d += 1 while d.saturday? || d.sunday? }
    d
  end
end

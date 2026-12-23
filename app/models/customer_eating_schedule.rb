# frozen_string_literal: true

# 客人專屬吃法表（客服設定「一天吃幾餐、吃哪些、日常還是加強」，系統依 EatingSchedulePlan 排出時間表，可列印放進包裹）。
#   meals_per_day 2 或 3
#   times         { "wake" => "07:00", "m1" => "08:00", "m2" => "12:30", "m3" => "18:30", "bed" => "23:00" }（都可空白）
#   exercise      有固定運動習慣（肉鹼會多一格「運動前」）
#   items         [{ "key" => "omnipotent", "level" => "normal|strong", "note" => "客服補充" }]
#   rows / tips   客服直接改過的表格和小提醒；空的就用系統依規則排的（之後改餐數、產品會自動重排）
class CustomerEatingSchedule < ApplicationRecord
  LOOKBACK_DAYS = 120 # 預設勾選：最近這麼多天買過、而且有吃法規則的產品
  TIME_KEYS = %w[wake m1 m2 m3 bed].freeze

  belongs_to :shopline_customer
  belongs_to :updated_by, class_name: "User", optional: true

  validates :meals_per_day, inclusion: { in: [2, 3] }

  def plan = EatingSchedulePlan.new(self)

  def item_keys = Array(items).map { |i| i["key"] }

  # 表格每一列 { "when", "time", "what" }：客服改過就用客服的
  def table_rows = Array(rows).presence || auto_rows

  def auto_rows
    plan.slots.map { |s| { "when" => s.label, "time" => s.time.to_s, "what" => s.entries.map { |e| "#{e.label} #{e.qty} #{e.unit}" }.join("、") } }
  end

  def tip_lines = (tips.presence || auto_tips).lines.map(&:strip).reject(&:blank?)

  def auto_tips
    plan.notes.map { |n| "#{n[:label]}（#{n[:level]}）：#{n[:note]}#{"　#{n[:extra]}" if n[:extra]}" }.join("\n")
  end

  def customized? = Array(rows).any? || tips.present?

  # 第一次打開：依最近買過的產品預先勾好（還沒存檔）
  def self.draft_for(customer, today: Time.current.in_time_zone("Asia/Taipei").to_date)
    new(shopline_customer: customer, meals_per_day: 3,
        items: recent_product_keys(customer, today).map { |k| { "key" => k, "level" => "normal" } })
  end

  # 最近買過、而且 EatingSchedulePlan 有規則的產品 key，最近買的在前
  def self.recent_product_keys(customer, today)
    names = ShoplineOrder.where(shopline_customer_id: customer.id, payment_status: "已付款")
                         .where("order_date >= ?", (today - LOOKBACK_DAYS).beginning_of_day)
                         .order(order_date: :desc).pluck(:product_name).compact
    matchers = CrmProduct.substring_matchers(keys: EatingSchedulePlan::RULES.keys)
    names.flat_map { |n| matchers.select { |_, subs| subs.any? { |s| n.include?(s) } }.keys }.uniq
  end
end

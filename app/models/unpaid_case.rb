# frozen_string_literal: true

# 一筆「待聯絡的未付款」：同一個 email 同一天的未付款／付款失敗訂單合併成一筆
# （客人常一直重刷，12/30 有人 5 張失敗單後才付成功）。
#
# 狀態：
#   pending        待聯絡（還沒付、沒聯絡、下單未滿 7 天）
#   contacted      已聯絡，等結果（聯絡後未滿 7 天）
#   recovered      聯絡後 7 天內回來付款／重新下單
#   not_recovered  聯絡後 7 天內沒回來（之後才買的記 late_paid）
#   late_paid      聯絡後超過 7 天才買
#   self_paid      客服聯絡前就自己付掉了
#   expired        沒聯絡，7 天內也沒回來
#   given_up       客服判斷不用聯絡
#   excluded       黑名單客人，不聯絡
class UnpaidCase < ApplicationRecord
  WINDOW = 7.days

  STATUS_LABELS = {
    "pending"       => "待聯絡",
    "contacted"     => "已聯絡・等結果",
    "recovered"     => "聯絡後回來買",
    "not_recovered" => "聯絡後沒回來",
    "late_paid"     => "聯絡後超過7天才買",
    "self_paid"     => "聯絡前自己付了",
    "expired"       => "沒聯絡・沒回來",
    "given_up"      => "不用聯絡",
    "excluded"      => "黑名單（不聯絡）"
  }.freeze
  OPEN_STATUSES = %w[pending contacted].freeze

  REASONS = ["中租零卡分期", "信用卡", "LINE Pay / Apple Pay", "銀行轉帳／ATM", "其他"].freeze

  has_many :unpaid_orders, dependent: :nullify
  has_many :contacts, -> { order(:contacted_at) }, class_name: "UnpaidCaseContact", dependent: :destroy
  belongs_to :shopline_customer, optional: true
  belongs_to :contacted_by, class_name: "User", optional: true

  scope :open_cases, -> { where(status: OPEN_STATUSES) }

  def self.reason_for(payment_method)
    m = payment_method.to_s
    if m.include?("中租") || m.include?("zingala") then "中租零卡分期"
    elsif m.include?("轉帳") || m.include?("ATM") then "銀行轉帳／ATM"
    elsif m.include?("LINE Pay") || m.include?("Apple Pay") || m.include?("Google Pay") then "LINE Pay / Apple Pay"
    elsif m.include?("信用卡") then "信用卡"
    else "其他"
    end
  end

  # 時間到了要換狀態的（待聯絡→過期、等結果→沒回來），頁面打開時順手更新
  def self.refresh_time_statuses!(now: Time.current)
    where(status: "pending", paid_order_number: nil, given_up: false, excluded_reason: nil)
      .where("first_ordered_at < ?", now - WINDOW).update_all(status: "expired", updated_at: now)
    where(status: "contacted", paid_order_number: nil)
      .where("contacted_at < ?", now - WINDOW).update_all(status: "not_recovered", updated_at: now)
  end

  def compute_status(now: Time.current)
    return "excluded" if excluded_reason.present?

    if paid_order_number.present?
      return "self_paid" unless contacted_at && paid_at && paid_at > contacted_at
      return paid_at <= contacted_at + WINDOW ? "recovered" : "late_paid"
    end
    return (now > contacted_at + WINDOW ? "not_recovered" : "contacted") if contacted_at
    return "given_up" if given_up

    first_ordered_at && now > first_ordered_at + WINDOW ? "expired" : "pending"
  end

  def refresh_status!(now: Time.current)
    update!(status: compute_status(now: now))
  end

  def status_label
    STATUS_LABELS[status] || status
  end

  def order_numbers
    unpaid_orders.map(&:order_number)
  end
end

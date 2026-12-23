# frozen_string_literal: true

# 吃法表的回訪紀錄（只有同事看得到，不會印給客人）。按品項記：同一個人可能全能還很多、清纖粉快沒了。
class EatingFollowUp < ApplicationRecord
  RESTOCK = {
    "link_sent" => "已提供連結",
    "waiting" => "待回覆",
    "paid" => "已付款",
    "not_now" => "這次不用補"
  }.freeze

  belongs_to :user, optional: true

  validates :product_key, inclusion: { in: EatingSchedulePlan::RULES.keys }
  validates :restock_status, inclusion: { in: RESTOCK.keys }, allow_blank: true
  validate :something_written

  scope :recent_first, -> { order(created_at: :desc) }

  # 每位客人每個品項最新一筆
  def self.latest_per_product
    where(id: select("DISTINCT ON (shopline_customer_id, product_key) id").order(:shopline_customer_id, :product_key, created_at: :desc))
  end

  def label = EatingSchedulePlan::RULES.dig(product_key, :label)
  def restock_label = RESTOCK[restock_status]

  private

  def something_written
    return if [usage_note, next_step, gift_note, restock_status, next_on].any?(&:present?)

    errors.add(:base, "至少填一欄")
  end
end

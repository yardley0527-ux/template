# frozen_string_literal: true

# 交給 Chloe 接手的紀錄（剛回購新客本月滿 $15,000）：同事在 LINE 群組告知 Chloe 後按「已告知 Chloe 接手」記一筆，
# 畫面上就會顯示誰、哪天告知的，避免漏交或重複交。
class ChloeHandoff < ApplicationRecord
  REASONS = {
    "new_repeat_15k" => "剛回購新客本月滿 $15,000"
  }.freeze

  belongs_to :shopline_customer
  belongs_to :user, optional: true

  validates :reason, inclusion: { in: REASONS.keys }

  scope :recent_first, -> { order(created_at: :desc, id: :desc) }

  # { customer_id => 最新一筆 }，只看 since 之後的（例如這個月、這張單之後）
  def self.latest_by_customer(ids, since: nil)
    scope = where(shopline_customer_id: ids)
    scope = scope.where("created_at >= ?", since) if since
    scope.includes(:user).recent_first.group_by(&:shopline_customer_id).transform_values(&:first)
  end

  def reason_label = REASONS[reason]
end

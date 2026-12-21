# IG 官方成效數據（Meta Graph API）。kind：account_day（帳號每日，external_id=日期）/ media（貼文、Reels）/ story（限動）
class IgInsightSnapshot < ApplicationRecord
  KINDS = %w[account_day media story].freeze
  validates :kind, inclusion: { in: KINDS }

  def m(key) = metrics[key.to_s]
end

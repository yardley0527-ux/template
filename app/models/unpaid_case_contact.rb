# frozen_string_literal: true

# 客服聯絡未付款客人的一次紀錄
class UnpaidCaseContact < ApplicationRecord
  CHANNELS = %w[IG LINE 電話 其他].freeze
  RESULTS  = ["客人說會付款", "客人要重新下單", "還在考慮", "沒有回覆", "客人說不要了", "其他"].freeze

  belongs_to :unpaid_case
  belongs_to :user, optional: true

  validates :channel, inclusion: { in: CHANNELS }
  validates :result, inclusion: { in: RESULTS }
end

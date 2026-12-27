# frozen_string_literal: true

# 公關品（老闆送給客人的產品）。一次送一筆，同一位客人可以有很多筆。
class PrGift < ApplicationRecord
  UNITS = %w[瓶 盒 包 組 個].freeze
  # 類別：一般公關品，或送給皇冠會員（💎 鑽石／👑 黃金）的贈品
  KINDS = %w[公關品 皇冠會員贈品].freeze
  CROWN_KIND = "皇冠會員贈品"
  # 沒列在這裡的產品預設用「瓶」；膠原蛋白是盒裝
  DEFAULT_UNITS = { "膠原蛋白" => "盒" }.freeze

  # 狀態：confirmed＝正式紀錄（已決定送）；pending＝Muse 建議、等老闆在 CRM 按「確認寄出」
  STATUSES = %w[confirmed pending].freeze
  SOURCE_MUSE = "muse"

  belongs_to :shopline_customer
  belongs_to :muse_account, optional: true

  validates :product_name, presence: true, length: { maximum: 50 }
  validates :quantity, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 999 }
  validates :unit, inclusion: { in: UNITS }
  validates :given_on, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :note, length: { maximum: 100 }
  validates :reason, length: { maximum: 200 }
  validates :status, inclusion: { in: STATUSES }

  scope :recent_first, -> { order(given_on: :desc, id: :desc) }
  # 報告、篩選、名單只算正式紀錄；待確認的只出現在客戶頁和「待確認公關品」
  scope :confirmed, -> { where(status: "confirmed") }
  scope :pending, -> { where(status: "pending") }

  def self.default_unit_for(product_name)
    DEFAULT_UNITS.fetch(product_name.to_s, "瓶")
  end

  def crown? = kind == CROWN_KIND
  def pending? = status == "pending"
  def from_muse? = source == SOURCE_MUSE

  # 待確認 → 正式紀錄（日期改成確認那天），並發 LINE 給物流
  def confirm!(by:)
    update!(status: "confirmed", given_on: Date.current, confirmed_by: by, confirmed_at: Time.current)
    PrGifts::ShippingNotice.call(self)
  end

  def summary
    "#{product_name} ×#{quantity}#{unit}"
  end
end

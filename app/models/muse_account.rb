# Muse 帳號：每個產品一個帳號（產品名稱、Muse 名字、連結、email、iPhone 密碼）
# webhook_token：這個帳號專屬的接收網址金鑰（/muse/webhook/:token），Muse 打過來的資料存 muse_records
class MuseAccount < ApplicationRecord
  has_many :muse_records, dependent: :destroy
  has_many :muse_member_queries, dependent: :delete_all
  has_many :muse_notice_acks, dependent: :delete_all

  validates :product_name, presence: true
  default_scope { order(:position, :id) }

  before_create { self.webhook_token ||= self.class.generate_token }

  def self.generate_token
    SecureRandom.hex(20)
  end

  def regenerate_webhook_token!
    update!(webhook_token: self.class.generate_token)
  end
end

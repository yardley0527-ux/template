# Muse 帳號：每個產品一個帳號（產品名稱、Muse 名字、連結、email、iPhone 密碼）
class MuseAccount < ApplicationRecord
  validates :product_name, presence: true
  default_scope { order(:position, :id) }
end

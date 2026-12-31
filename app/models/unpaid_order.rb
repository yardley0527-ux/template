# frozen_string_literal: true

# 一張未付款／付款失敗的訂單（訂單檔裡的商品列合併成一列，商品放在 items）。
# 由 UnpaidOrders::Ingest 在匯入訂單檔時寫入；不放進 shopline_orders，所以營收報表不受影響。
class UnpaidOrder < ApplicationRecord
  STATUSES = %w[未付款 付款失敗].freeze

  belongs_to :unpaid_case, optional: true
end

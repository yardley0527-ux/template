class IgBroadcastRecipient < ApplicationRecord
  STATUSES = { "pending" => "等待發送", "sending" => "發送中", "sent" => "已發送", "failed" => "失敗", "stopped" => "已停止（沒發）" }.freeze

  belongs_to :ig_broadcast
  belongs_to :ig_conversation, optional: true
end

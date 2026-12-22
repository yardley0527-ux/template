# 一次「一鍵發送」：發給誰、發了什麼、每個人有沒有成功。
class IgBroadcast < ApplicationRecord
  belongs_to :ig_broadcast_template, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  has_many :recipients, class_name: "IgBroadcastRecipient", dependent: :delete_all

  def counts = recipients.group(:status).count

  def finish_if_done!
    update!(status: "done", finished_at: Time.current) if status == "sending" && !recipients.where(status: %w[pending sending]).exists?
  end
end

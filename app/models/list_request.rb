# frozen_string_literal: true

# 建名單需求（見 db/migrate/20270101100000_create_list_requests.rb）。
# 流程：pending（剛送出或退回重撈）→ processing（Claude 正在撈）→ ready（草稿好了等確認）／failed → created（已建立名單）。
class ListRequest < ApplicationRecord
  STATUS_LABELS = {
    "pending" => "等 Claude 撈", "processing" => "Claude 撈名單中", "ready" => "草稿好了，等你確認",
    "failed" => "撈不出來", "created" => "已建立名單", "cancelled" => "已取消"
  }.freeze
  OPEN = %w[pending processing ready failed].freeze

  belongs_to :user, optional: true
  belongs_to :message_list, optional: true

  validates :description, :sent_on, :target_product, presence: true
  validates :status, inclusion: { in: STATUS_LABELS.keys }

  scope :open_first, -> { order(Arel.sql("CASE WHEN status IN ('ready','failed','pending','processing') THEN 0 ELSE 1 END"), id: :desc) }

  def status_label = STATUS_LABELS.fetch(status, status)
  def people = Array(emails)
  def default_name = "#{target_product} #{sent_on.month}/#{sent_on.day}｜#{description.to_s.gsub(/\s+/, ' ').truncate(20)}"

  # 退回重撈：把這次意見加在之前的後面，清掉草稿
  def send_back!(note)
    stamp = Time.current.strftime("%-m/%-d %H:%M")
    update!(status: "pending", feedback: [feedback.presence, "#{stamp} #{note.strip}"].compact.join("\n"), emails: [], segments: {}, summary: nil, error: nil)
  end
end

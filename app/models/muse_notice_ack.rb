# 某個 Muse 對某則公告的讀取與回報（一個帳號一則公告一列）。
# status：nil＝讀過還沒回報、received 已收到、applied 已套用、blocked 卡住（note 寫原因）
class MuseNoticeAck < ApplicationRecord
  belongs_to :muse_notice
  belongs_to :muse_account

  STATUSES = {
    "received" => { label: "已收到", color: "#5a6b7d", bg: "#e8edf2" },
    "applied"  => { label: "已套用", color: "#2e6b3f", bg: "#e2f1e6" },
    "blocked"  => { label: "卡住",   color: "#8a5a12", bg: "#f6ead3" },
  }.freeze

  # Muse 可能送中文或英文
  ALIASES = {
    "received" => "received", "已收到" => "received", "收到" => "received",
    "applied" => "applied", "done" => "applied", "已套用" => "applied", "已完成" => "applied", "完成" => "applied",
    "blocked" => "blocked", "卡住" => "blocked", "無法" => "blocked", "無法套用" => "blocked",
  }.freeze

  validates :status, inclusion: { in: STATUSES.keys }, allow_nil: true

  def self.normalize_status(value)
    ALIASES[value.to_s.strip.downcase]
  end

  def label
    status ? STATUSES[status][:label] : "已讀取"
  end
end

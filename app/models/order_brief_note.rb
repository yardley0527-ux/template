# frozen_string_literal: true

# 某一天訂單簡報的手寫重點（AI 暫停時由本機 Claude Code 寫好存進來）。
# highlights 格式同 OrderBrief::Highlights：[{ "title" => ..., "details" => [...] }]
# actions：下一步行動，格式同 highlights（每條＝做什麼，details＝對誰、用什麼、什麼時候）
# crm_todos：同一天訂單整理給 CRM 部門的今日待辦（純文字，報告中心「CRM 今日待辦」顯示）
class OrderBriefNote < ApplicationRecord
  validates :report_date, presence: true, uniqueness: true
end

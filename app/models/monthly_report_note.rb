# frozen_string_literal: true

# 每月營運報表的手寫分析（由本機 Claude Code 依報表數字寫好存進來）。
# sections：{ "summary" => [...], "history" => [...], "new_old" => [...], "actions" => [...] }
#   每段格式同訂單簡報重點：[{ "title" => ..., "details" => [...] }]
#   summary＝頁首總結；history／new_old＝放在兩張 SL 總表下面；actions＝建議做法
# data_through：寫分析時資料到哪一天（頁面顯示，提醒之後的匯入不會自動改分析）
class MonthlyReportNote < ApplicationRecord
  SECTIONS = %w[summary history new_old actions].freeze

  validates :report_month, presence: true, uniqueness: true

  def self.latest = order(report_month: :desc).first

  def items(key) = Array(sections[key.to_s])
end

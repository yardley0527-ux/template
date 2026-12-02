# frozen_string_literal: true

# 每月營運報表：營運每月月初手做的兩張表，改成 CRM 自動算。
# 營運的習慣是三年放在一起看、框出每一欄表現最好的月份，再往下分析，所以一頁列出全部年份。
# 報告中心（/order_briefs）「每月」分頁也顯示同一份（MonthlyReportPage＋monthly_reports/_report）。
class MonthlyReportsController < ApplicationController
  include MonthlyReportPage

  def index
    load_monthly_report
  end
end

# frozen_string_literal: true

# 每月營運報表：營運每月月初手做的兩張表，改成 CRM 自動算。
# 營運的習慣是三年放在一起看、框出每一欄表現最好的月份，再往下分析，所以一頁列出全部年份。
class MonthlyReportsController < ApplicationController
  # 每欄「最好」＝三年所有月份裡最大值（新舊比例另外用顏色分 ≥1 / <1）
  BEST_COLUMNS = %i[revenue orders customers avg_order repeat_rate new_members
                    new_customers new_amount new_avg old_customers old_amount old_avg
                    new_repeat_customers new_repeat_amount].freeze

  def index
    @years = MonthlyReport.years.sort
    @by_year = @years.to_h { |y| [y, MonthlyReport.cached(y)] }
    all = @by_year.values.flatten
    @best = BEST_COLUMNS.to_h { |col| [col, all.filter_map { |m| m.public_send(col) }.max] }
    @best_month = BEST_COLUMNS.to_h { |col| [col, all.select { |m| m.public_send(col) && m.public_send(col) == @best[col] }.map(&:month)] }
    @data_through = MonthlyReport.new(@years.last).data_through
    @ytd_month = ytd_month
    @ytd = @years.to_h { |y| [y, ytd(@by_year[y])] }
  end

  private

  # 三年同期比較只比「已經過完的月份」：今天 12/1 → 1–11 月
  def ytd_month
    today = Date.current
    today.month == 1 ? 12 : today.month - 1
  end

  def ytd(months)
    ms = months.select { |m| m.month.month <= @ytd_month }
    { revenue: ms.sum(&:revenue), orders: ms.sum(&:orders), new_customers: ms.sum(&:new_customers),
      new_amount: ms.sum(&:new_amount), old_amount: ms.sum(&:old_amount), new_members: ms.sum(&:new_members),
      new_repeat_customers: ms.sum(&:new_repeat_customers) }
  end
end

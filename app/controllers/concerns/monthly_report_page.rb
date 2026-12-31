# frozen_string_literal: true

# 每月營運報表的資料準備：/monthly_reports 和報告中心「每月」分頁共用。
module MonthlyReportPage
  extend ActiveSupport::Concern

  # 每欄「最好」＝三年所有月份裡最大值（新舊比例另外用顏色分 ≥1 / <1）
  BEST_COLUMNS = %i[revenue orders customers avg_order repeat_rate new_members
                    new_customers new_amount new_avg old_customers old_amount old_avg
                    new_repeat_customers new_repeat_amount].freeze

  private

  def load_monthly_report
    @years = MonthlyReport.years.sort
    @by_year = @years.to_h { |y| [y, MonthlyReport.cached(y)] }
    all = @by_year.values.flatten
    @best = BEST_COLUMNS.to_h { |col| [col, all.filter_map { |m| m.public_send(col) }.max] }
    @best_month = BEST_COLUMNS.to_h { |col| [col, all.select { |m| m.public_send(col) && m.public_send(col) == @best[col] }.map(&:month)] }
    @data_through = MonthlyReport.new(@years.last).data_through
    @ytd_month = ytd_month
    @ytd = @years.to_h { |y| [y, ytd(@by_year[y])] }
    @pay_months = pay_months
    @pay = PaymentMix.new(pay_month)
    @mr_note = MonthlyReportNote.latest
  end

  # 付款方式排行：可選 2024/1～本月，預設上個月（月初做月報的習慣）
  def pay_month
    picked = begin
      Date.strptime(params[:pay_month].to_s, "%Y-%m")
    rescue ArgumentError
      nil
    end
    @pay_months.include?(picked) ? picked : Date.current.prev_month.beginning_of_month
  end

  def pay_months
    first = Date.new(MonthlyReport::FIRST_YEAR, 1, 1)
    current = Date.current.beginning_of_month
    (0..((current.year - first.year) * 12 + current.month - first.month)).map { |i| current.months_ago(i) }
  end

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

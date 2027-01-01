# frozen_string_literal: true

# 日／週／月消費排行：選一天、一週（週一到週日）或一個月，看已付款金額前 10 名，可切「全部／新客／舊客」。
# 新客＝第一筆已付款訂單（以 email 判定）落在這段期間；舊客＝之前就買過。
# 計算在 SpendingRankingsReport#period_ranking，口徑跟全期排行一樣（一張訂單只算一次總額）。
class PeriodSpendingRankingsController < ApplicationController
  FIRST_DATE = Date.new(2025, 1, 1)
  LIMIT = 10
  PERIODS = { "day" => "日排行", "week" => "週排行", "month" => "月排行" }.freeze
  TYPES = { "all" => "全部", "new" => "新客", "old" => "舊客" }.freeze

  def index
    @period = PERIODS.key?(params[:period]) ? params[:period] : "day"
    @type   = TYPES.key?(params[:type]) ? params[:type] : "all"
    @latest = latest_order_date
    @date   = parse_date(params[:date]) || @latest
    @date   = @date.clamp(FIRST_DATE, @latest)

    @from, @to = range_for(@period, @date)
    @prev_date = @from - 1 >= FIRST_DATE ? @from - 1 : nil
    @next_date = @to <= @latest ? @to : nil
    @label = label_for(@period, @from, @to)

    report = SpendingRankingsReport.new
    result = report.period_ranking(Time.zone.local(@from.year, @from.month, @from.day),
                                   Time.zone.local(@to.year, @to.month, @to.day), limit: LIMIT)
    everyone = result[:all_rows]
    new_rows = everyone.select { |t| t[:new_customer] }
    old_rows = everyone.reject { |t| t[:new_customer] }
    @summary = {
      total_amount: result[:total_amount], buyer_count: result[:buyer_count], order_count: result[:order_count],
      new_amount: new_rows.sum { |t| t[:amount] }, new_count: new_rows.size,
      old_amount: old_rows.sum { |t| t[:amount] }, old_count: old_rows.size
    }

    segment = { "all" => everyone, "new" => new_rows, "old" => old_rows }[@type]
    @rows = segment.first(LIMIT).each_with_index.map { |t, i| t.merge(rank: i + 1) }
    emails = @rows.map { |t| t[:email] }
    snapshots = report.customer_snapshots(emails)
    products = report.products_in_period(emails, Time.zone.local(@from.year, @from.month, @from.day),
                                         Time.zone.local(@to.year, @to.month, @to.day))
    @rows = @rows.map { |t| t.merge(snapshot: snapshots[t[:email]] || {}, products: products[t[:email]] || []) }
  end

  private

  # 資料只到最後一次匯入的那天（今天的訂單明天早上才匯入），預設看最近有訂單的那天
  def latest_order_date
    d = ShoplineOrder.valid_paid.maximum(:order_date)&.to_date
    [d || Date.current, Date.current].min
  end

  def range_for(period, date)
    case period
    when "week"  then [date.beginning_of_week(:monday), date.beginning_of_week(:monday) + 7]
    when "month" then [date.beginning_of_month, date.beginning_of_month.next_month]
    else [date, date + 1]
    end
  end

  def label_for(period, from, to)
    case period
    when "week"  then "#{from.strftime('%Y/%m/%d')}（一）–#{(to - 1).strftime('%m/%d')}（日）"
    when "month" then from.strftime("%Y 年 %-m 月")
    else "#{from.strftime('%Y/%m/%d')}（#{%w[日 一 二 三 四 五 六][from.wday]}）"
    end
  end

  def parse_date(str)
    return nil unless str.to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)

    Date.iso8601(str)
  rescue ArgumentError
    nil
  end
end

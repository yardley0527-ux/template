# frozen_string_literal: true

# 每月營運報表：營運每月月初手做的兩張表（營業額／訂單／客人／回購率／新會員、新舊客），改成 CRM 自動算
class MonthlyReportsController < ApplicationController
  def index
    @years = MonthlyReport.years
    @year = @years.include?(params[:year].to_i) ? params[:year].to_i : @years.first
    @months = MonthlyReport.cached(@year)
    @data_through = MonthlyReport.new(@year).data_through
  end
end

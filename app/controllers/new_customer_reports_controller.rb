# frozen_string_literal: true

# 新客月報：每個月新客買了哪些產品，打開就算到最新（NewCustomerProductReport）。
# 2026-12-02 起取代原本寫死的 8/18 Artifact 連結清單。
class NewCustomerReportsController < ApplicationController
  # 庫存欄要顯示的特殊說明（優先於庫存狀態）。2026-12-02 使用者：美白已改版。
  STOCK_NOTES = { "美白" => "已改版" }.freeze

  def index
    @years = NewCustomerProductReport.years
    @year = @years.include?(params[:year].to_i) ? params[:year].to_i : @years.first
    @report = NewCustomerProductReport.cached(@year)
    @stock = CrmProduct.for_analysis.pluck(:label, :availability_status).to_h
    @products = @report.products.sort_by { |p| -@report.total_for(p) }
    @data_through = MonthlyReport.new(@year).data_through
  end
end

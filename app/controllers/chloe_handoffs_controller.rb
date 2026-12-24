# frozen_string_literal: true

# 「已在 LINE 群組告知 Chloe 接手」：記一筆，回到原本的頁面
class ChloeHandoffsController < ApplicationController
  def create
    customer = ShoplineCustomer.find(params[:customer_id])
    h = ChloeHandoff.new(shopline_customer: customer, user: current_user,
                         reason: params[:reason], note: params[:note].to_s.strip.presence)
    back = safe_back
    if h.save
      redirect_to back, notice: "已記錄：#{customer.full_name.presence || '客人'} 已告知 Chloe 接手"
    else
      redirect_to back, alert: "沒有記錄：#{h.errors.full_messages.to_sentence}"
    end
  end

  private

  def safe_back
    path = params[:back].to_s
    path.start_with?("/") && !path.start_with?("//") ? path : (request.referer.presence || root_path)
  end
end

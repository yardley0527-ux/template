# frozen_string_literal: true

# Muse 建議、還沒確認的公關品（只有 owner）。按「確認寄出」才變正式紀錄並 LINE 通知物流。
class PendingPrGiftsController < ApplicationController
  before_action { redirect_to(root_path, alert: "只有老闆（管理員）可以確認公關品") unless current_user.admin? }

  def index
    @gifts = PrGift.pending.includes(:shopline_customer, :muse_account).order(created_at: :desc).to_a
    @recent = PrGift.confirmed.where(source: PrGift::SOURCE_MUSE).includes(:shopline_customer).order(created_at: :desc).limit(30).to_a
  end
end

# frozen_string_literal: true

# 客人專屬吃法表：客戶資料頁、皇冠會員頁都連得到；能開這兩頁其中一頁的人就能用（見 XHR_ENDPOINT_PAGES）。
class EatingSchedulesController < ApplicationController
  before_action :load_customer

  def show
    @schedule = @customer.customer_eating_schedule || CustomerEatingSchedule.draft_for(@customer)
    @plan = @schedule.plan
    @recent_keys = CustomerEatingSchedule.recent_product_keys(@customer, today)
  end

  def update
    @schedule = @customer.customer_eating_schedule || @customer.build_customer_eating_schedule
    p = params.fetch(:schedule, {})
    picked = Array(p[:keys]).map(&:to_s) & EatingSchedulePlan::RULES.keys
    levels = p[:levels]&.to_unsafe_h || {}
    item_notes = p[:item_notes]&.to_unsafe_h || {}
    @schedule.assign_attributes(
      meals_per_day: p[:meals_per_day].to_i,
      times: (p[:times]&.to_unsafe_h || {}).slice(*CustomerEatingSchedule::TIME_KEYS).transform_values { |v| v.to_s.strip.first(10) },
      exercise: p[:exercise] == "1",
      items: EatingSchedulePlan::RULES.keys.select { |k| picked.include?(k) }.map { |k|
        { "key" => k, "level" => levels[k] == "strong" ? "strong" : "normal", "note" => item_notes[k].to_s.strip.first(200) }
      },
      note: p[:note].to_s.strip.first(1000),
      updated_by: current_user
    )
    if @schedule.save
      redirect_to customer_eating_schedule_path(@customer), notice: "吃法表已儲存，可以按「列印」。"
    else
      redirect_to customer_eating_schedule_path(@customer), alert: "沒有儲存：#{@schedule.errors.full_messages.to_sentence}"
    end
  end

  def print
    @schedule = @customer.customer_eating_schedule
    return redirect_to(customer_eating_schedule_path(@customer), alert: "請先儲存吃法表再列印") unless @schedule

    @plan = @schedule.plan
    render layout: false
  end

  private

  def load_customer
    @customer = ShoplineCustomer.find(params[:customer_id])
  end

  def today = Time.current.in_time_zone("Asia/Taipei").to_date
end

# frozen_string_literal: true

# 客人專屬吃法表：客戶資料頁、皇冠會員頁都連得到；能開這兩頁其中一頁的人就能用（見 XHR_ENDPOINT_PAGES）。
class EatingSchedulesController < ApplicationController
  before_action :load_customer

  def show
    @schedule = @customer.customer_eating_schedule || CustomerEatingSchedule.draft_for(@customer)
    @plan = @schedule.plan
    @recent_keys = CustomerEatingSchedule.recent_product_keys(@customer, today)
    @follow_ups = EatingFollowUp.where(shopline_customer_id: @customer.id).includes(:user).recent_first.group_by(&:product_key)
    @follow_up_keys = (@schedule.item_keys + @recent_keys + @follow_ups.keys).uniq & EatingSchedulePlan::RULES.keys
  end

  # 回訪紀錄（按品項，只有同事看得到）
  def follow_up
    p = params.fetch(:follow_up, {})
    f = EatingFollowUp.new(shopline_customer_id: @customer.id, user: current_user,
                           product_key: p[:product_key].to_s,
                           usage_note: p[:usage_note].to_s.strip.first(1000).presence,
                           next_step: p[:next_step].to_s.strip.first(1000).presence,
                           gift_note: p[:gift_note].to_s.strip.first(1000).presence,
                           restock_status: p[:restock_status].presence,
                           next_on: (Date.parse(p[:next_on]) rescue nil))
    if f.save
      redirect_to customer_eating_schedule_path(@customer, anchor: "fu-#{f.product_key}"), notice: "已記錄 #{f.label} 的回訪。"
    else
      redirect_to customer_eating_schedule_path(@customer, anchor: "fu-#{f.product_key}"), alert: "沒有記錄：#{f.errors.full_messages.to_sentence}"
    end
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
        { "key" => k, "level" => levels[k] == "strong" ? "strong" : "normal", "note" => item_notes[k].to_s.strip.first(200),
          "dm" => p[:dms_submitted].blank? || Array(p[:dms]).include?(k) ? "1" : "0",
          "meal" => (p[:meals]&.to_unsafe_h || {})[k].to_s.presence }.compact
      },
      note: p[:note].to_s.strip.first(1000),
      updated_by: current_user
    )
    if params[:regenerate].present?
      @schedule.rows = []
      @schedule.tips = nil
    else
      # 跟系統排的一樣就不存，之後改餐數、產品時表格會自動跟著重排
      edited = Array(p[:rows]&.to_unsafe_h&.values || p[:rows]).filter_map { |r|
        r = r.to_h.transform_keys(&:to_s)
        next if r["delete"] == "1" || (r["when"].to_s.strip.empty? && r["what"].to_s.strip.empty?)
        %w[when time what].to_h { |k| [k, r[k].to_s.strip.first(200)] }
      }
      tips = p[:tips].to_s.gsub("\r\n", "\n").strip.first(3000)
      # 表格沒被動過（跟打開時看到的一樣）：原本是自動的就繼續自動（餐數、產品改了會跟著重排）
      shown_rows = (JSON.parse(params[:shown_rows].to_s) rescue nil)
      was_auto = params[:was_auto] == "1"
      unchanged_rows = edited == shown_rows
      unchanged_tips = tips == params[:shown_tips].to_s.gsub("\r\n", "\n").strip
      @schedule.rows = (unchanged_rows && was_auto) || edited == @schedule.auto_rows ? [] : edited
      @schedule.tips = (unchanged_tips && was_auto) || tips == @schedule.auto_tips.strip ? nil : tips.presence
    end
    saved = @schedule.save
    if saved && params[:then_print].present?
      redirect_to print_customer_eating_schedule_path(@customer)
    elsif saved
      redirect_to customer_eating_schedule_path(@customer), notice: params[:regenerate].present? ? "已依設定重新排好表格。" : "吃法表已儲存，可以按「列印」。"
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

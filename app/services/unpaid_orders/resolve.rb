# frozen_string_literal: true

module UnpaidOrders
  # 匯入已付款訂單後跑：還沒付的未付款客人，看有沒有付掉了。
  #   - 同一張訂單號碼後來變成已付款（補付款）：付款時間記「這次匯入發現的時間」（訂單號碼的時間是原本下單時間）
  #   - 同一個 email 在未付款之後另外下了一張已付款訂單（重新下單）：付款時間用那張訂單的下單時間
  # 有付 → 依有沒有聯絡、聯絡後幾天，狀態變成 self_paid / recovered / late_paid。
  class Resolve
    LOOKBACK = 60.days

    def self.call(now: Time.current)
      new(now).call
    end

    def initialize(now)
      @now = now
    end

    def call
      resolved = 0
      UnpaidCase.where(paid_order_number: nil).where("case_date >= ?", (@now - LOOKBACK).to_date)
                .includes(:unpaid_orders).find_each do |kase|
        resolved += 1 if resolve(kase)
        kase.refresh_status!(now: @now) if kase.status != kase.compute_status(now: @now)
      end
      { resolved: resolved }
    end

    private

    def resolve(kase)
      same = ShoplineOrder.valid_paid.where(order_number: kase.order_numbers).pick(:order_number)
      if same
        kase.update!(paid_order_number: same, paid_at: @now, paid_same_order: true, paid_amount: kase.amount)
        return true
      end

      since = kase.first_ordered_at || kase.case_date.in_time_zone
      day0 = Time.utc(since.year, since.month, since.day) # shopline_orders.order_date 存台灣日期的 00:00 UTC
      candidates = ShoplineOrder.valid_paid.where(email: kase.email).where("order_date >= ?", day0)
                                .group(:order_number).pluck(:order_number, Arel.sql(ShoplineOrder::TOTAL_SQL))
      hit = candidates.filter_map { |no, total|
        at = Ingest.ordered_at_for(no)
        [no, at, total] if at && at > since
      }.min_by { |_, at, _| at }
      return false unless hit

      kase.update!(paid_order_number: hit[0], paid_at: hit[1], paid_same_order: false, paid_amount: hit[2])
      true
    end
  end
end

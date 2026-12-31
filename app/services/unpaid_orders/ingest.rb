# frozen_string_literal: true

module UnpaidOrders
  # 匯入訂單檔時，付款狀態是「未付款／付款失敗」的商品列不進 shopline_orders，改交給這裡：
  # 同一張訂單的商品列合併成一筆 UnpaidOrder，再把同一個 email 同一天的訂單合併成一筆 UnpaidCase。
  #
  #   rows: [{ raw: {order_number:, product_name:, ...}（PaidOrdersWorkbookImporter#extract_row 的結果） }, ...]
  class Ingest
    def self.call(rows, import_run_id: nil)
      new(rows, import_run_id).call
    end

    def initialize(rows, import_run_id)
      @rows = rows
      @import_run_id = import_run_id
    end

    def call
      touched = Set.new
      @rows.group_by { |r| r[:order_number].to_s.strip }.each do |order_number, lines|
        next if order_number.empty?

        order = upsert_order(order_number, lines)
        touched << [order.email, order.order_date] if order.email.present? && order.order_date
      end
      touched.each { |email, date| rebuild_case(email, date) }
      { orders: @rows.map { |r| r[:order_number] }.uniq.size, cases: touched.size }
    end

    # 訂單號碼 #YYYYMMDDHHMMSS… 是 UTC 下單時間（同 PaidOrdersWorkbookImporter#order_date_for）
    def self.ordered_at_for(order_number)
      m = order_number.to_s.match(/\A#(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})/)
      return nil unless m

      Time.utc(*m.captures.map(&:to_i)).in_time_zone
    rescue ArgumentError
      nil
    end

    private

    def upsert_order(order_number, lines)
      first = lines.first
      ordered_at = self.class.ordered_at_for(order_number) || parse_time(first[:order_date])
      email = ShoplineCustomer.normalize_email(first[:email])

      order = UnpaidOrder.find_or_initialize_by(order_number: order_number)
      order.assign_attributes(
        ordered_at: ordered_at,
        order_date: ordered_at&.to_date,
        email: email,
        customer_name: first[:customer_name].to_s.strip.presence,
        phone: ShoplineCustomer.normalize_phone(first[:phone]),
        instagram_account: ShoplineCustomer.normalize_ig(first[:instagram_account]),
        membership_level: lines.map { |l| l[:membership_level].to_s.strip.presence }.compact.first,
        city: lines.map { |l| l[:city].to_s.strip.presence }.compact.first,
        payment_status: first[:payment_status].to_s.strip,
        payment_method: first[:payment_method].to_s.strip.presence,
        total_amount: lines.map { |l| l[:total_amount].to_f }.max,
        items: lines.map { |l|
          { "name" => l[:product_name].to_s.strip, "qty" => l[:quantity].to_i, "price" => l[:checkout_amount].to_f }
        },
        shopline_customer_id: email && ShoplineCustomer.where(email: email).pick(:id),
        import_run_id: @import_run_id
      )
      order.save!
      order
    end

    def rebuild_case(email, date)
      kase = UnpaidCase.find_or_initialize_by(email: email, case_date: date)
      orders = UnpaidOrder.where(email: email, order_date: date).order(:ordered_at).to_a
      biggest = orders.max_by { |o| o.total_amount.to_f }
      latest = orders.last

      kase.assign_attributes(
        customer_name: latest.customer_name,
        phone: orders.map(&:phone).compact.last,
        instagram_account: orders.map(&:instagram_account).compact.last,
        membership_level: orders.map(&:membership_level).compact.last,
        shopline_customer_id: orders.map(&:shopline_customer_id).compact.last,
        first_ordered_at: orders.map(&:ordered_at).compact.min,
        amount: biggest.total_amount,
        items_summary: summarize(biggest.items),
        payment_methods: orders.map(&:payment_method).compact.uniq,
        payment_statuses: orders.map(&:payment_status).compact.uniq,
        attempts: orders.size,
        reason: UnpaidCase.reason_for(latest.payment_method)
      )
      kase.excluded_reason = blacklist_reason(kase)
      kase.status = kase.compute_status if kase.new_record? || kase.excluded_reason.present? || kase.status == "excluded"
      kase.save!
      UnpaidOrder.where(id: orders.map(&:id)).update_all(unpaid_case_id: kase.id)
      kase
    end

    def summarize(items)
      items.to_a.map { |i| i["qty"].to_i > 1 ? "#{i['name']} ×#{i['qty']}" : i["name"] }.uniq.join("、").truncate(250)
    end

    # 黑名單／品牌大使黑名單的客人不聯絡（同訊息名單的排除規則）
    def blacklist_reason(kase)
      ids = ShoplineCustomer.where(email: kase.email).pluck(:id)
      ids << kase.shopline_customer_id if kase.shopline_customer_id
      return nil if ids.empty?

      profiles = CustomerProfile.where(shopline_customer_id: ids.uniq)
      return "黑名單" if profiles.where(blacklisted: true).exists?
      return "品牌大使黑名單" if profiles.where(brand_ambassador_blacklisted: true).exists?

      nil
    end

    def parse_time(value)
      case value
      when Time, DateTime then value.to_time.in_time_zone
      when Date then value.in_time_zone
      when String then Time.zone.parse(value)
      end
    rescue ArgumentError
      nil
    end
  end
end

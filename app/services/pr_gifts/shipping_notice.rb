# frozen_string_literal: true

module PrGifts
  # 決定送公關品時（Muse 送來「已決定」，或老闆在 CRM 按「確認寄出」），
  # 立刻推到有訂閱「pr_gift_shipping」的 LINE 群組（物流）。
  # 只帶物流要的：客人、IG、卡別、隨哪張單、送什麼、理由；不帶電話、地址、email。
  # 發過就記 line_notified_at，同一筆不會重複發。回傳發送的群組數（沒設定 LINE、沒有訂閱群組都回 0）。
  class ShippingNotice
    TOPIC = "pr_gift_shipping"
    CUSTOMER_URL = "https://st-crm-v2.onrender.com/customers/%d#pr-gifts"
    RECENT_ORDER_DAYS = 14

    def self.call(gift, line: nil)
      new(gift, line: line).call
    end

    def initialize(gift, line: nil)
      @gift = gift
      @line = line
    end

    def call
      return 0 if @gift.pending? || @gift.line_notified_at.present?
      return 0 unless LineBot::Client.configured?

      groups = LineBotGroup.subscribed_to(TOPIC).to_a
      return 0 if groups.empty?

      line = @line || LineBot::Client.new
      groups.each { |g| line.push_text(g.group_id, message) }
      @gift.update_columns(line_notified_at: Time.current)
      groups.size
    rescue StandardError => e
      Rails.logger.warn("[pr_gift_shipping] LINE 推播失敗：#{e.class}: #{e.message}")
      0
    end

    def message
      c = @gift.shopline_customer
      who = @gift.from_muse? ? "Muse #{@gift.muse_account&.muse_name.presence || @gift.muse_account&.product_name}" : @gift.confirmed_by.presence || @gift.created_by
      ig = @gift.ig_account.presence || c.instagram_account.to_s.sub(%r{\Ahttps?://(www\.)?instagram\.com/}i, "").delete_prefix("@").delete_suffix("/").presence
      lines = ["🎁 公關品出貨#{@gift.crown? ? '（👑 皇冠會員贈品）' : ''}"]
      lines << "客人：#{c.full_name.presence || '（沒有姓名）'}（#{ig ? "IG @#{ig}｜" : ''}#{c.membership_level.presence || '一般'}）"
      lines << order_line(c)
      lines << "要送：#{@gift.summary}"
      lines << "理由：#{@gift.reason}" if @gift.reason.present?
      lines << "備註：#{@gift.note}" if @gift.note.present?
      lines << "決定：#{who}"
      lines << "CRM：#{format(CUSTOMER_URL, c.id)}"
      lines.join("\n")
    end

    private

    def order_line(customer)
      if @gift.order_number.present?
        order = ShoplineOrder.where(order_number: @gift.order_number).order(:id).first
        return "隨單：##{@gift.order_number}#{order&.order_date ? "（#{order.order_date.in_time_zone('Asia/Taipei').strftime('%m/%d')} 下單）" : '（CRM 還沒匯入這張單）'}"
      end

      recent = ShoplineOrder.where(shopline_customer_id: customer.id)
                            .where("order_date >= ?", RECENT_ORDER_DAYS.days.ago)
                            .where.not(order_number: [nil, ""]).order(order_date: :desc).first
      if recent
        "隨單：沒有指定。她最近一張是 ##{recent.order_number}（#{recent.order_date.in_time_zone('Asia/Taipei').strftime('%m/%d')}），請確認要不要隨這張寄"
      else
        "隨單：沒有指定，最近 #{RECENT_ORDER_DAYS} 天也沒有訂單，請確認要隨下一張單還是單獨寄"
      end
    end
  end
end

# frozen_string_literal: true

module IgBroadcasts
  # 把一次發送裡「等待發送」的人一個一個發完；每個人依序收到模板裡的每一則。
  # 某一則失敗就停在那個人（標失敗、寫原因），換下一個人。中斷（重新部署）時，頁面上按「繼續發送」會接著發還沒輪到的人；
  # 中斷當下正在發的那位會停在「發送中」，可能只收到一部分，要人工確認。
  class Sender
    PAUSE = 0.3 # 同一個人的訊息之間稍停，確保順序

    def self.call(broadcast, client: nil) = new(broadcast, client).call

    def initialize(broadcast, client)
      @broadcast = broadcast
      account = IgInbox::Client.account(broadcast.account_key)
      @client = client || (account && IgInbox::Client.new(account))
      @messages = IgBroadcastTemplate.messages_for(broadcast.parts)
    end

    def call
      @broadcast.recipients.where(status: "pending").order(:id).each { |r| deliver(r) }
      @broadcast.finish_if_done!
    end

    private

    def deliver(recipient)
      # 先搶到這個人（pending → sending），避免兩個發送同時跑時同一個人收到兩次
      return if IgBroadcastRecipient.where(id: recipient.id, status: "pending").update_all(status: "sending", updated_at: Time.current).zero?

      return fail!(recipient, "找不到 @#{@broadcast.account_key} 的 Meta 設定") unless @client

      conversation = recipient.ig_conversation
      last = conversation&.last_customer_message_at
      return fail!(recipient, "客人最後一則訊息超過 24 小時，Meta 不允許發送") if last.nil? || last < IgConversation::STANDARD_WINDOW.ago

      @messages.each_with_index do |m, i|
        sleep PAUSE if i.positive? && PAUSE.positive?
        body = m[:image] ? @client.send_image(recipient.igsid, m[:image]) : @client.send_text(recipient.igsid, m[:text])
        conversation.ig_messages.create!(message_id: body["message_id"].presence || "crm-#{SecureRandom.uuid}", from_customer: false,
                                         text: m[:image] ? "（圖片）" : m[:text], sent_at: Time.current, sent_by_user_id: @broadcast.created_by_id)
      end
      conversation.refresh_state!
      recipient.update!(status: "sent", sent_at: Time.current, error: nil)
    rescue IgInbox::Client::Error, ActiveRecord::ActiveRecordError => e
      fail!(recipient, e.message)
    end

    def fail!(recipient, message)
      recipient.update!(status: "failed", error: message.to_s.truncate(250))
    end
  end
end

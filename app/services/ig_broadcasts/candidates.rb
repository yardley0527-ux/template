# frozen_string_literal: true

module IgBroadcasts
  # 誰回了限動（或私訊）關鍵字：每位客人取最新一則符合的訊息，標出現在能不能發。
  # 能發的條件（Meta 規定）：客人最後一則訊息在 24 小時內。
  class Candidates
    WINDOW = IgConversation::STANDARD_WINDOW
    Row = Struct.new(:conversation, :message, :state, :replied, keyword_init: true) do
      def username = conversation.customer_username
      def igsid = conversation.customer_igsid
      def ready? = state == :ready
      # 客人回 +1 之後，我們已經回過他（例如 Chloe 在 IG App 手動傳過了）：預設不勾，避免重複發
      # 還剩多久不能發
      def expires_at = conversation.last_customer_message_at && conversation.last_customer_message_at + WINDOW
    end

    STATE_LABELS = { ready: "可以發", sent: "這個模板發過了", expired: "超過 24 小時，不能發" }.freeze

    def self.normalize(text) = text.to_s.unicode_normalize(:nfkc).gsub(/\s+/, "").downcase

    def self.keywords(input) = input.to_s.split(/[,，、\s]+/).map { |k| normalize(k) }.reject(&:blank?).uniq

    def initialize(account_key:, keywords:, since:, story_only: true, template: nil, now: Time.current)
      @account_key = account_key
      @keywords = self.class.keywords(keywords)
      @since = since
      @story_only = story_only
      @template = template
      @now = now
    end

    def call
      return [] if @keywords.empty?

      scope = IgMessage.joins(:ig_conversation).includes(ig_conversation: :ig_messages)
                       .where(ig_conversations: { account_key: @account_key }, from_customer: true)
                       .where("ig_messages.sent_at >= ?", @since)
      scope = scope.where(story_reply: true) if @story_only
      latest = {}
      scope.order(sent_at: :desc).each do |m|
        next unless matches?(m.text)

        latest[m.ig_conversation_id] ||= m
      end

      sent_igsids = already_sent_igsids(latest.values.map { |m| m.ig_conversation.customer_igsid })
      rows = latest.values.map do |m|
        c = m.ig_conversation
        Row.new(conversation: c, message: m, state: state_for(c, sent_igsids),
                replied: c.ig_messages.any? { |x| !x.from_customer && x.sent_at > m.sent_at })
      end
      order = { ready: 0, sent: 1, expired: 2 }
      rows.sort_by { |r| [order[r.state], r.replied ? 1 : 0, -r.message.sent_at.to_i] }
    end

    private

    def matches?(text)
      t = self.class.normalize(text)
      @keywords.any? { |k| t.include?(k) }
    end

    def state_for(conversation, sent_igsids)
      return :sent if sent_igsids.include?(conversation.customer_igsid)
      return :expired if conversation.last_customer_message_at.nil? || conversation.last_customer_message_at < @now - WINDOW

      :ready
    end

    # 同一個模板已經成功發過的人，不再列為可發（避免同一套訊息發兩次）
    def already_sent_igsids(igsids)
      return Set.new unless @template

      IgBroadcastRecipient.joins(:ig_broadcast)
                          .where(ig_broadcasts: { ig_broadcast_template_id: @template.id }, igsid: igsids, status: %w[pending sending sent])
                          .pluck(:igsid).to_set
    end
  end
end

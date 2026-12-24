# frozen_string_literal: true

module IgInbox
  # 把 IG 最近有動靜的對話抓進 ig_conversations / ig_messages，重算「最後一句是不是客人講的」。
  # 第一次抓 14 天；之後從上次同步前 1 小時開始抓（重疊一點，避免漏掉）。
  # ManyChat 自動回覆也是從官方帳號送出，所以被 ManyChat 回過的對話算「已回」。
  class Sync
    FIRST_LOOKBACK = 14.days

    # only: 只同步這個帳號；since: 指定從什麼時候開始抓（一鍵發送頁「重新抓最近 24 小時」用）
    def self.call(only: nil, since: nil) = new(only: only, since: since).call

    def initialize(only: nil, since: nil)
      @only = only
      @since = since
    end

    def call
      result = { conversations: 0, messages: 0, errors: [] }
      Client.accounts.each do |account|
        next if @only && account.key != @only

        since = @since || ((IgConversation.where(account_key: account.key).maximum(:last_message_at) || FIRST_LOOKBACK.ago) - 1.hour)
        since = [since, backfill_since(account)].compact.min
        Client.new(account).conversations(since: since).each do |c|
          result[:messages] += save_conversation(account, c)
          result[:conversations] += 1
        end
      rescue Client::Error => e
        result[:errors] << "#{account.key}: #{e.message}"
      end
      result
    end

    private

    # 回覆的是哪一張限動：Meta 給的 reply_to 有時只有連結，限動 ID 在連結的 asset_id
    def story_id(m)
      reply = m.dig("story", "reply_to") or return nil
      reply["id"].presence || reply["link"].to_s[/[?&]asset_id=(\d+)/, 1]
    end

    # 舊版同步沒抓附件，存成佔位字的訊息：往回多抓一次把類型和縮圖補上（補過就有 media_kind，不會再抓）
    BACKFILL = 30.days
    def backfill_since(account)
      old = IgMessage.joins(:ig_conversation).where(ig_conversations: { account_key: account.key })
                     .where(text: IgMessage::OLD_PLACEHOLDER, media_kind: nil).where("sent_at >= ?", BACKFILL.ago)
      old.minimum(:sent_at)&.-(1.hour)
    end

    # 沒有文字的訊息：從附件或分享判斷是什麼，抓縮圖網址和連結
    def media_of(m)
      att = Array(m.dig("attachments", "data")).first || {}
      share = Array(m.dig("shares", "data")).first || {}
      image = att["image_data"] || {}
      video = att["video_data"] || {}
      kind =
        if att["sticker"].present? || image["render_as_sticker"] || image["animated_gif_url"].present? then "sticker"
        elsif image.present? then "image"
        elsif video.present? then "video"
        elsif att["audio_data"].present? then "audio"
        elsif share.present? || att["generic_template"].present? then "share"
        elsif att["file_url"].present? then "file"
        elsif m.dig("story", "mention").present? then "story_mention"
        elsif m["is_unsupported"] then "unsupported"
        elsif m["message"].blank? then "unknown"
        end
      url = image["preview_url"].presence || image["url"].presence || video["preview_url"].presence ||
            image["animated_gif_preview_url"].presence || att["sticker"].presence || m.dig("story", "mention", "link").presence
      link = share["link"].presence || att.dig("generic_template", "url").presence || video["url"].presence || att["file_url"].presence
      { media_kind: kind, media_url: url, media_link: link }
    end

    def save_conversation(account, c)
      own_ids = [account.ig_user_id, account.page_id].compact_blank
      customer = Array(c.dig("participants", "data")).find do |p|
        !own_ids.include?(p["id"].to_s) && p["username"].to_s.downcase != account.key
      end
      return 0 unless customer

      conversation = IgConversation.find_or_initialize_by(account_key: account.key, conversation_id: c["id"])
      conversation.update!(customer_igsid: customer["id"].to_s, customer_username: customer["username"].presence || conversation.customer_username)

      now = Time.current
      rows = Array(c.dig("messages", "data")).map do |m|
        media = media_of(m)
        { ig_conversation_id: conversation.id, message_id: m["id"],
          from_customer: m.dig("from", "id").to_s == customer["id"].to_s,
          text: m["message"].presence || IgMessage.label_for(media[:media_kind]),
          **media,
          sent_at: Time.zone.parse(m["created_time"].to_s),
          story_reply: m.dig("story", "reply_to").present?, story_id: story_id(m),
          created_at: now, updated_at: now }
      end
      return 0 if rows.empty?

      before = conversation.ig_messages.count
      # 已存過的訊息只補「是不是回覆限動」，其他欄位不動
      IgMessage.upsert_all(rows, unique_by: :message_id, update_only: %i[story_reply story_id text media_kind media_url media_link])
      conversation.refresh_state!
      conversation.ig_messages.count - before
    end
  end
end

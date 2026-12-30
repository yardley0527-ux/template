# frozen_string_literal: true

# 「等客人回覆」名單：傳私訊（記「暫時沒回覆」）之後，她有沒有在 IG 回訊息
#   - CRM 自己同步的官方 IG 私訊（ig_messages，from_customer 且晚於那筆紀錄）
#   - aespa（Muse）送進來的 IG 私訊名單：最後一則是客人傳的、日期在那筆紀錄當天或之後
# 回傳 { shopline_customer_id => Reply(at:, where:, text:) }，沒回的不在 Hash 裡
class CrownReplyDetector
  Reply = Struct.new(:at, :where, :text, keyword_init: true)
  TZ = "Asia/Taipei"

  def self.call(follow_ups)
    follow_ups = Array(follow_ups).select { |f| f.shopline_customer&.instagram_account.present? }
    return {} if follow_ups.empty?

    by_handle = {}
    follow_ups.each do |f|
      h = Muse::MemberLookup.normalize(f.shopline_customer.instagram_account)
      by_handle[h] = f if h
    end
    return {} if by_handle.empty?

    out = {}
    put = lambda do |f, reply|
      cur = out[f.shopline_customer_id]
      out[f.shopline_customer_id] = reply if cur.nil? || reply.at > cur.at
    end

    convs = IgConversation.where("lower(customer_username) IN (?)", by_handle.keys).pluck(:id, :customer_username, :account_key)
    conv_map = convs.to_h { |id, u, key| [id, [u.downcase, key]] }
    if conv_map.any?
      since = by_handle.values.map(&:created_at).min
      IgMessage.where(ig_conversation_id: conv_map.keys, from_customer: true).where("sent_at > ?", since)
               .order(:sent_at).pluck(:ig_conversation_id, :sent_at, :text, :media_kind).each do |cid, at, text, kind|
        handle, key = conv_map[cid]
        f = by_handle[handle]
        next unless f && at > f.created_at

        put.call(f, Reply.new(at: at.in_time_zone(TZ), where: "官方 @#{key}", text: text.presence || (kind.present? ? "（#{kind}）" : nil)))
      end
    end

    MuseRecord.ig_list.includes(:muse_account).find_each do |r|
      fields = r.ig_fields
      f = by_handle[fields[:handle]]
      next unless f && fields[:last_message_on] && fields[:last_from].to_s.match?(/customer|客人/i)
      next if fields[:last_message_on] < f.created_at.in_time_zone(TZ).to_date

      put.call(f, Reply.new(at: fields[:last_message_on].in_time_zone(TZ), where: r.muse_account&.product_name.presence || "aespa", text: fields[:note]))
    end
    out
  end
end

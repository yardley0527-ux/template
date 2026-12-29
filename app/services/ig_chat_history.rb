# frozen_string_literal: true

# 這些 IG 帳號有沒有在 IG 跟我們聊過，兩邊一起看，任何一邊有對話就算聊過：
# - CRM 自己跟 Meta 同步的官方帳號私訊（ig_conversations）
# - aespa（Muse）送進來的 IG 私訊／IG 名單（16 個帳號都有）
# 回傳 { "ig帳號" => Chat(last_on: 最後對話日, accounts: [在哪些帳號聊過]) }；沒聊過的不會出現在 Hash 裡。
class IgChatHistory
  Chat = Struct.new(:last_on, :accounts, keyword_init: true)

  def self.normalize(raw) = Muse::MemberLookup.normalize(raw)

  def self.call(raw_handles)
    handles = raw_handles.map { |h| normalize(h) }.compact.uniq
    return {} if handles.empty?

    out = {}
    add = lambda do |handle, date, account|
      chat = (out[handle] ||= Chat.new(last_on: nil, accounts: []))
      chat.last_on = [chat.last_on, date].compact.max
      chat.accounts |= [account] if account.present?
    end

    IgConversation.where("lower(customer_username) IN (?)", handles)
                  .pluck(:customer_username, :last_message_at, :account_key).each do |u, at, key|
      add.call(u.downcase, at&.in_time_zone("Asia/Taipei")&.to_date, "@#{key}")
    end

    MuseRecord.ig_list.includes(:muse_account).find_each do |r|
      f = r.ig_fields
      next unless f[:handle] && handles.include?(f[:handle])

      add.call(f[:handle], f[:last_message_on], r.muse_account&.product_name)
    end
    out
  end
end

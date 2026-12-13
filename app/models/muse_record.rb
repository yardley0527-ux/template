# Muse 整理好送進來的一筆資料。payload 是原始 JSON，title/content/record_type 是抽出來方便看的欄位。
class MuseRecord < ApplicationRecord
  belongs_to :muse_account

  TITLE_KEYS   = %w[title subject name question 標題 主題 問題].freeze
  CONTENT_KEYS = %w[content summary text body answer message 內容 摘要 回答].freeze
  TYPE_KEYS    = %w[type record_type category kind 類型 分類].freeze
  ID_KEYS      = %w[id external_id record_id uuid].freeze

  # Muse 送來的一筆 Hash → 新增或更新（有 id 就用 id 去重，同一筆重送只會更新）
  def self.ingest!(account, item, received_at: Time.current)
    external_id = pick(item, ID_KEYS)
    record = external_id ? find_or_initialize_by(muse_account: account, external_id: external_id) : new(muse_account: account)
    record.assign_attributes(
      record_type: pick(item, TYPE_KEYS)&.truncate(100),
      title: pick(item, TITLE_KEYS)&.truncate(250),
      content: pick(item, CONTENT_KEYS) || (item.size == 1 ? item.values.first.to_s : nil),
      payload: item,
      received_at: received_at
    )
    record.save!
    record
  end

  def self.pick(item, keys)
    keys.each do |k|
      v = item[k]
      next if v.nil? || (v.respond_to?(:empty?) && v.empty?)
      return v.is_a?(String) ? v : v.to_json
    end
    nil
  end
end

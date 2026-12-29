# Muse 整理好送進來的一筆資料。payload 是原始 JSON，title/content/record_type 是抽出來方便看的欄位。
class MuseRecord < ApplicationRecord
  belongs_to :muse_account
  has_many :muse_customer_notes, dependent: :delete_all

  TITLE_KEYS   = %w[title subject name question 標題 主題 問題].freeze
  CONTENT_KEYS = %w[content summary text body answer message 內容 摘要 回答].freeze
  TYPE_KEYS    = %w[type record_type category kind 類型 分類].freeze
  ID_KEYS      = %w[id external_id record_id uuid].freeze

  # Muse 送來的一筆 Hash → 新增或更新（有 id 就用 id 去重，同一筆重送只會更新）
  def self.ingest!(account, item, received_at: Time.current)
    external_id = pick(item, ID_KEYS)
    record = external_id ? find_or_initialize_by(muse_account: account, external_id: external_id) : new(muse_account: account)
    # 貼文／限動的圖片轉存 Cloudinary；重送沒帶圖時保留上次存好的圖
    kept = record.payload.is_a?(Hash) ? record.payload["crm_image_urls"] : nil
    item = item.merge("crm_image_urls" => kept) if kept.present? && item["crm_image_urls"].blank?
    # 工作紀錄名單上同事在 CRM 打的勾，aespa 重送同一筆時保留
    done = record.payload.is_a?(Hash) ? record.payload["crm_done"] : nil
    item = item.merge("crm_done" => done) if done.present?
    item = Muse::ImageStore.process!(account, item, previous: record.payload)
    record.assign_attributes(
      record_type: pick(item, TYPE_KEYS)&.truncate(100),
      title: pick(item, TITLE_KEYS)&.truncate(250),
      content: pick(item, CONTENT_KEYS) || (item.size == 1 ? item.values.first.to_s : nil),
      payload: item,
      received_at: received_at
    )
    record.save!
    MuseCustomerNote.sync_from!(record)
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

  # ── IG 名單（record_type 含 IG）──────────────────────────────
  # Muse 送結構化欄位就直接用；只送一段文字 content 的話用關鍵字拆：
  # 「IG帳號 @x <連結> 最後訊息 2026-08-26 類型 詢問購買 備註 ... 來源 @y 未回覆私訊 待2027-01-13關心」
  IG_LABELS = %w[最後訊息 類型 備註 來源].freeze

  # 私訊管理只看 IG 名單／IG 私訊；IG 成效用的貼文、限動、數據不算
  DM_TYPES = %w[IG私訊].freeze
  WORKLOG = "工作紀錄"

  # 工作紀錄：Chloe 在 Muse 交代 aespa 的事、查到的結論、附的客人名單
  def worklog_date
    Date.parse(payload["date"].to_s)
  rescue Date::Error
    received_at.in_time_zone("Asia/Taipei").to_date
  end

  def worklog_customers
    Array(payload["customers"]).filter_map do |c|
      c = { "ig_account" => c } if c.is_a?(String)
      next unless c.is_a?(Hash)

      raw = c["ig_account"] || c["ig"] || c["instagram"]
      ig = IgChatHistory.normalize(raw)
      email = ShoplineCustomer.normalize_email(c["email"])
      email = nil unless email&.include?("@")
      { raw: raw.to_s.presence || email.to_s, ig: ig, email: email, key: ig || email || raw.to_s.strip,
        name: c["name"].presence, note: (c["note"] || c["reason"]).presence,
        crm_note: (c["crm_note"] || c["customer_note"]).to_s.strip.presence }
    end
  end
  PERFORMANCE_TYPES = %w[IG貼文 IG限動 IG貼文數據 IG帳號每日數據].freeze
  scope :ig_list, -> { where("record_type ILIKE ?", "%IG%").where.not(record_type: PERFORMANCE_TYPES) }

  def ig_fields
    @ig_fields ||= begin
      p = payload.is_a?(Hash) ? payload : {}
      text = content.to_s
      parsed = parse_ig_text(text)
      handle = (p["ig_account"] || p["ig"] || p["ig_username"] || p["instagram"] || parsed[:handle] || title).to_s
      handle = handle.sub(%r{\Ahttps?://(www\.)?instagram\.com/}i, "").delete_prefix("@").delete_suffix("/").strip.downcase
      {
        handle: handle.presence,
        url: p["url"].presence || parsed[:url] || (handle.present? ? "https://www.instagram.com/#{handle}/" : nil),
        last_message_on: to_date(p["last_message_at"] || p["last_message_on"] || p["first_message_at"] || parsed[:last_message_on]),
        first_message_on: to_date(p["first_message_at"]),
        last_from: p["last_message_from"].presence,
        inquiry_type: (p["inquiry_type"] || p["intent"] || p["category"] || parsed[:inquiry_type]).presence,
        note: (p["note"] || p["summary"] || p["memo"] || parsed[:note]).presence,
        source: (p["source"] || p["source_type"] || parsed[:source]).presence,
        products_asked: Array(p["products_asked"]).compact_blank,
        status: (p["status"] || parsed[:status]).presence,
        follow_up_on: to_date(p["follow_up_on"] || p["follow_up_date"] || parsed[:follow_up_on])
      }
    end
  end

  private

  def parse_ig_text(text)
    out = {}
    out[:handle] = text[/IG帳號\s*@?([\w.]+)/, 1]
    out[:url] = text[%r{https?://(?:www\.)?instagram\.com/[\w./]+}]
    out[:last_message_on] = text[/最後訊息\s*(\d{4}-\d{1,2}-\d{1,2})/, 1]
    out[:inquiry_type] = segment(text, "類型")
    out[:note] = segment(text, "備註")
    if (src = segment(text, "來源"))
      out[:source] = src[/@[\w.]+/] || src
      rest = src.sub(/@[\w.]+/, "").sub(/待\s*\d{4}-\d{1,2}-\d{1,2}\s*關心/, "").strip
      out[:status] = rest.presence
    end
    out[:follow_up_on] = text[/待\s*(\d{4}-\d{1,2}-\d{1,2})\s*關心/, 1]
    out
  end

  # 取「標籤 」後面到下一個標籤之前的文字
  def segment(text, label)
    others = (IG_LABELS - [label]).map { |l| Regexp.escape(l) }.join("|")
    text[/#{Regexp.escape(label)}\s*(.+?)(?=\s+(?:#{others})\s|\z)/m, 1]&.strip
  end

  def to_date(v)
    v.present? ? Date.parse(v.to_s) : nil
  rescue ArgumentError
    nil
  end
end

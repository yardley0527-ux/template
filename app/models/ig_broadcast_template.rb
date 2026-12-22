# 一鍵發送用的訊息模板：依序發出的多則訊息（文字或圖片）。
class IgBroadcastTemplate < ApplicationRecord
  # IG 每則私訊最多 1,000 字，太長的文字發送時會在換行處自動拆成好幾則
  TEXT_LIMIT = 1000

  belongs_to :user, optional: true
  has_many :ig_broadcasts, dependent: :nullify

  validates :account_key, :name, presence: true
  validate :parts_present

  # 表單每格一則（空的略過）；格子內容是「[圖片] https://…」就當圖片發
  def self.parts_from_form(texts)
    Array(texts).map(&:to_s).map(&:strip).reject(&:blank?).map do |t|
      url = t[/\A\[圖片\]\s*(https?:\/\/\S+)\z/, 1]
      url ? { "type" => "image", "url" => url } : { "type" => "text", "text" => t }
    end
  end

  # 實際要發的每一則（長文字已拆好）
  def self.messages_for(parts)
    Array(parts).flat_map do |p|
      p["type"] == "image" ? [{ image: p["url"] }] : split_text(p["text"].to_s).map { |t| { text: t } }
    end
  end

  def self.split_text(text, limit = TEXT_LIMIT)
    return [text] if text.length <= limit

    chunks = []
    current = +""
    text.each_line do |line|
      while line.length > limit # 單行就超過上限（很少見）：硬切
        chunks << current.rstrip unless current.blank?
        current = +""
        chunks << line[0, limit]
        line = line[limit..]
      end
      if current.length + line.length > limit
        chunks << current.rstrip
        current = +""
      end
      current << line
    end
    chunks << current.rstrip unless current.blank?
    chunks.reject(&:blank?)
  end

  def message_count = self.class.messages_for(parts).size

  private

  def parts_present
    errors.add(:parts, "至少要有一則訊息") if parts.blank?
  end
end

class IgMessage < ApplicationRecord
  belongs_to :ig_conversation
  belongs_to :sent_by_user, class_name: "User", optional: true

  MEDIA_LABELS = {
    "image" => "傳了圖片", "video" => "傳了影片", "audio" => "傳了語音", "file" => "傳了檔案",
    "share" => "分享了貼文", "sticker" => "傳了貼圖", "story_mention" => "在限動提到我們",
    "unsupported" => "IG 不支援顯示的訊息"
  }.freeze
  # 舊版同步存的字：沒抓附件前，所有沒文字的訊息都寫成這句
  OLD_PLACEHOLDER = "（圖片、貼圖或分享貼文）"

  def self.label_for(kind)
    "（#{MEDIA_LABELS[kind] || '圖片、貼圖或分享貼文'}）"
  end
end

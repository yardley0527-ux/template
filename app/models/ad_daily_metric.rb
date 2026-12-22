# Meta 廣告每日數據（廣告層級）。見 MetaAds::DailySync。
class AdDailyMetric < ApplicationRecord
  # 常用成果：actions 存 Meta 的 action_type => 數量
  RESULT_LABELS = {
    "link_click" => "連結點擊", "landing_page_view" => "頁面瀏覽", "ig_profile_visit" => "IG 主頁瀏覽",
    "onsite_conversion.messaging_conversation_started_7d" => "開始私訊", "omni_purchase" => "購買",
    "video_view" => "影片觀看", "follow" => "追蹤"
  }.freeze

  def self.spend_between(range) = where(day: range).sum(:spend).to_f.round
end

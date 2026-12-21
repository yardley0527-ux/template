# IG 貼文／限動成效的一次抓取紀錄（IgInbox::Insights 每次抓都存一筆），看發布後幾小時的成長用
class IgInsightPoint < ApplicationRecord
  def m(key) = metrics[key.to_s]
  def hours_after_post = posted_at ? (captured_at - posted_at) / 3600.0 : nil
end

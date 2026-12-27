# frozen_string_literal: true

class LineBotGroup < ApplicationRecord
  # 群組可以訂閱的報告；新加入的群組預設什麼都不收，要到 /line_bot_groups 勾選
  TOPICS = {
    "seo_daily" => "SEO 日報（平日 10:00）",
    "site_health" => "Claude SEO 外掛每週報告（週五上午）",
    "order_brief" => "訂單簡報（匯入前一天訂單後）",
    "crm_birthdays" => "黑金卡生日＋高消費客人（週一 10:00）",
    "crm_returns" => "久未消費黑金卡回來了（匯入前一天訂單後）",
    "sales_daily" => "銷售日報：訂單數量、月業績、卡別年齡、熱銷（匯入前一天訂單後）",
    "muse_daily_report" => "Muse IG 日報（每天 10:00）",
    "pr_gift_shipping" => "公關品出貨通知（決定送公關品時立刻發，給物流）"
  }.freeze

  validates :group_id, presence: true, uniqueness: true

  scope :active, -> { where(active: true) }
  scope :subscribed_to, ->(topic) { active.where("? = ANY(subscriptions)", topic) }

  before_validation { self.subscriptions = Array(subscriptions).compact_blank.uniq & TOPICS.keys }
end

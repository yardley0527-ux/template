# frozen_string_literal: true

# 訂單來源的顯示文字與連回 IG 官方成效的連結（IG 成效頁、會員訂單都用）
module IgOrderSourcesHelper
  def ig_source_products
    @ig_source_products ||= IgInsights::StoryBoard.new(day: Date.current).products
  end

  def ig_source_label(src)
    return "沒有來源資料" unless src

    product = ig_source_products[src.account_key].presence || (src.account_key && "@#{src.account_key}")
    day = src.day && "#{src.day.month}/#{src.day.day}"
    case src.level
    when "card" then "IG 限動・#{product}・#{day}・第 #{src.card_index} 張"
    when "set" then "IG 限動・#{product}・#{day}（整組連結）"
    when "account" then "IG・#{product} 帳號（沒追到哪一組）"
    when "ig" then "IG（沒有專屬連結，帳號不明）"
    when "unknown" then "GA4 還在處理，稍後再看"
    else "其他來源：#{src.ga_label || '不明'}"
    end
  end

  # card / set 才連回那組限動（card 會捲到那一張）
  def ig_source_link(src, text = nil)
    text ||= ig_source_label(src)
    return content_tag(:span, text) unless src&.attributable?

    anchor = src.card_index ? "card-#{src.account_key.parameterize}-#{src.card_index}" : "set-#{src.account_key.parameterize}"
    link_to "#{text} ↗", ig_insights_path(tab: "home", day: src.day.iso8601, open: src.account_key, card: src.card_index, anchor: anchor)
  end
end

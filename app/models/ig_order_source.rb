# frozen_string_literal: true

# 一筆訂單的進站來源（GA4 購買事件），level 是能追到哪一層：
#   card    — 專屬連結，追到某組限動的第 N 張
#   set     — 專屬連結，追到某組限動（整組共用連結）
#   account — utm_campaign 只帶帳號（igs_slim），追到帳號
#   ig      — 從 IG 進站但沒有專屬連結（instagram.com referral），帳號不明
#   other   — 其他來源（LINE、Omnichat、直接進站…）
#   unknown — GA4 還沒處理完（(not set)）
class IgOrderSource < ApplicationRecord
  LEVELS = %w[card set account ig other unknown].freeze
  ATTRIBUTABLE = %w[card set].freeze
  IG_SOURCES = /\A(l\.|m\.|www\.)?instagram(\.com)?\z|\Aig\z/i

  def self.key(order_number) = order_number.to_s.delete("#").strip

  # GA4 一列 → level 與對到的帳號／日期／張數
  def self.classify(source:, medium:, campaign:, content:, accounts:)
    by_short = accounts.index_by { |k| IgStoryLink.short(k) }
    if (m = campaign.to_s.match(/\A#{IgStoryLink::PREFIX}_([a-z0-9]+)(?:_(\d{8}))?\z/i)) && (key = by_short[m[1].downcase])
      day = m[2] && (Date.strptime(m[2], "%Y%m%d") rescue nil)
      card = content.to_s[/\Acard(\d+)\z/i, 1]&.to_i
      return { level: "account", account_key: key } unless day
      return { level: card ? "card" : "set", account_key: key, day: day, card_index: card }
    end
    return { level: "unknown" } if [source, medium].all? { |v| v.blank? || v == "(not set)" }
    return { level: "ig" } if source.to_s.match?(IG_SOURCES)

    { level: "other" }
  end

  def attributable? = ATTRIBUTABLE.include?(level)

  def ga_label
    [ga_source, ga_medium].reject { |v| v.blank? || v.start_with?("(") }.join(" / ").presence ||
      (ga_source == "(direct)" ? "直接進站" : nil)
  end
end

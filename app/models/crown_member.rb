# frozen_string_literal: true

# 皇冠會員（CrownMemberSync 從訂單重算，不要手動改；不影響原本會員卡別）。
#   👑 黃金皇冠：連續 2 個月，每月消費 ≥ $20,000
#   💎 鑽石皇冠：連續 2 個月，每月消費 ≥ $30,000；或一個月消費 ≥ $60,000（一次買足兩個月）
#   每月消費＝已付款訂單加總（同一張訂單取 MAX(total_amount)，台灣時間月份）
#   降級：連續 2 個整月沒達鑽石標準、但黃金資格還在 → 黃金皇冠
#   取消：連續 2 個整月沒達黃金標準 → tier 清空（這一列保留，歷史紀錄不消失）
#   中間只有 1 個月沒達標不影響。
class CrownMember < ApplicationRecord
  GOLD_THRESHOLD = 20_000
  DIAMOND_THRESHOLD = 30_000
  DIAMOND_SINGLE_MONTH = DIAMOND_THRESHOLD * 2
  MIN_STREAK = 2
  GRACE_MONTHS = 2
  TIERS = {
    "diamond" => { name: "鑽石皇冠", icon: "💎", threshold: DIAMOND_THRESHOLD, color: "#2f5d8a", bg: "#e3ecf6" },
    "gold"    => { name: "黃金皇冠", icon: "👑", threshold: GOLD_THRESHOLD,    color: "#8a6d1f", bg: "#f3e9c9" }
  }.freeze

  belongs_to :shopline_customer

  scope :current, -> { where.not(tier: nil) }
  scope :lapsed,  -> { where(tier: nil) }

  def self.tier_name(t) = t && "#{TIERS.dig(t, :icon)} #{TIERS.dig(t, :name)}"

  def active? = tier.present?
  def threshold = TIERS.dig(tier || "gold", :threshold)
  def color = TIERS.dig(tier || best_tier, :color)
  def label = active? ? "#{self.class.tier_name(tier)}・連續 #{streak} 個月" : "曾為#{self.class.tier_name(best_tier)}"
  # 目前等級：本月已達標（missed_months 是同步時算的，含本月）
  def met_this_month? = active? && missed_months.empty?
  # 上個月已經沒達標、本月是最後機會（本月沒達標，下個月就降級／取消）
  def last_chance? = active? && missed_months.size >= GRACE_MONTHS

  def best_longest = best_tier == "diamond" ? diamond_longest : gold_longest

  def tooltip
    parts = []
    parts << "鑽石達標月份：#{diamond_months.last(12).join('、')}" if diamond_months.any?
    parts << "黃金達標月份：#{gold_months.last(12).join('、')}"
    parts << "未達標：#{missed_months.join('、')}" if missed_months.any?
    parts << "一個月滿 $#{DIAMOND_SINGLE_MONTH.to_s.reverse.scan(/\d{1,3}/).join(",").reverse} 也算鑽石"
    parts << "連續 #{GRACE_MONTHS} 個整月沒達標就降級／取消"
    parts.join("\n")
  end
end

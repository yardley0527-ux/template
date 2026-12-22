# frozen_string_literal: true

# IG 限動專屬連結：同一組（帳號＋日期）共用 utm_campaign，每張導購卡用 utm_content=cardN 分辨。
# 客人點了→官網→結帳，GA4 會把這次工作階段的 UTM 記在購買事件上，IgInsights::OrderSourceSync 再用訂單號對回 CRM。
class IgStoryLink < ApplicationRecord
  SOURCE = "instagram"
  MEDIUM = "ig_story"
  PREFIX = "igs"

  belongs_to :user, optional: true
  validates :account_key, :day, :target_url, presence: true
  validates :target_url, format: { with: %r{\Ahttps://(www\.)?yardley\.tw/}i, message: "要是官網 https://www.yardley.tw/ 的網址" }
  before_validation :fill_utm

  def self.short(key) = key.to_s.delete_prefix("shengting.").delete_prefix("shengting_").gsub(/[^a-z0-9]/i, "")
  def self.campaign_for(key, day) = "#{PREFIX}_#{short(key)}_#{day.strftime('%Y%m%d')}"
  def self.content_for(index) = index ? "card#{index}" : "set"

  def url
    uri = URI(target_url)
    params = URI.decode_www_form(uri.query.to_s).reject { |k, _| k.start_with?("utm_") }
    params += [["utm_source", SOURCE], ["utm_medium", MEDIUM], ["utm_campaign", utm_campaign], ["utm_content", utm_content]]
    uri.query = URI.encode_www_form(params)
    uri.to_s
  end

  private

  def fill_utm
    return unless account_key && day

    self.utm_campaign = self.class.campaign_for(account_key, day)
    self.utm_content = self.class.content_for(card_index)
  end
end

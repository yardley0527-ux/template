# 直播訊息模板：員工直播時套用的熟客打招呼／催單／倒數訊息，以及 2025–2026 直播工作表的原文。
# 內容寫在 config/livestream_scripts.json，要改模板或補新場次請 Claude 改那個檔。
class LivestreamScriptsController < ApplicationController
  CONFIG_PATH = Rails.root.join("config/livestream_scripts.json")
  TABS = [["templates", "模板"], ["history", "歷年原文"]].freeze

  def index
    data = self.class.data
    @sections  = data.fetch("sections", [])
    @templates = data.fetch("templates", [])
    @history   = data.fetch("history", [])
    @tab       = TABS.map(&:first).include?(params[:tab]) ? params[:tab] : "templates"
    @styles    = data.fetch("styles", [{ "key" => "original", "name" => "原版" }])
    @style     = @styles.map { |s| s["key"] }.include?(params[:style]) ? params[:style] : "original"
    @section   = @sections.map { |s| s["key"] }.include?(params[:section]) ? params[:section] : nil
    @history   = @history.select { |h| h[@section].present? } if @section && @tab == "history"
  end

  def self.data
    JSON.parse(File.read(CONFIG_PATH))
  end
end

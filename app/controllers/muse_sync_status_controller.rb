# frozen_string_literal: true

# aespa 讀同步狀態（公開端點，用 Muse 金鑰）：GET <網域>/muse/sync_status
# 每個聊天室最後一次送資料進 CRM 是什麼時候、今天該送沒送。aespa 跟 Chloe 說「已同步」之前要先看這裡。
class MuseSyncStatusController < ActionController::Base
  include MuseTokenAuth
  skip_forgery_protection
  before_action :require_muse_account!

  def show
    render json: self.class.payload
  end

  def self.payload(now = Time.current)
    rows, unknown = MuseSyncChannel.statuses(now)
    {
      ok: true,
      checked_at: now.in_time_zone(MuseSyncChannel::TZ).iso8601,
      missing: rows.select { |r| r[:status] == "missing" }.map { |r| r[:channel].name },
      channels: rows.map do |r|
        c = r[:channel]
        { name: c.name, kind: MuseSyncChannel::KINDS[c.kind], frequency: MuseSyncChannel::FREQUENCIES[c.frequency],
          due_hour: c.frequency == "daily" ? c.due_hour : nil, status: r[:status], label: r[:label],
          last_received_at: r[:last_at]&.in_time_zone(MuseSyncChannel::TZ)&.iso8601, last_title: r[:last]&.title, today_count: r[:today_count] }
      end,
      unregistered_rooms: unknown.map { |u| { room: u[:name], last_received_at: u[:last_at]&.in_time_zone(MuseSyncChannel::TZ)&.iso8601 } },
      how_to_report: "missing 是今天該送進 CRM 卻還沒送的聊天室。跟 Chloe 回報時要照實說哪些聊天室還沒同步，不能說「都同步了」。送資料時 payload 要帶 room（聊天室名稱），CRM 才知道是哪個聊天室送的。"
    }
  end
end

# frozen_string_literal: true

# Muse 同步狀態：aespa 在 Muse 的每個聊天室（和自動送的資料）該多久送一次資料進 CRM、最後一次是什麼時候。
# 聊天室：aespa 送進來的資料 payload 帶 "room"（聊天室名稱，表情符號和空白不影響比對）就算這個聊天室送的。
# record_type 有填的話，這個類型的資料也算（例如「廣告報告」算 Chloe｜廣告受眾）。
class MuseSyncChannel < ApplicationRecord
  TZ = "Asia/Taipei"
  FREQUENCIES = { "daily" => "每天", "weekly" => "每週", "as_needed" => "有事才送" }.freeze
  KINDS = { "room" => "聊天室", "feed" => "自動資料" }.freeze

  validates :name, presence: true, uniqueness: true
  validates :frequency, inclusion: { in: FREQUENCIES.keys }
  validates :kind, inclusion: { in: KINDS.keys }
  validates :due_hour, inclusion: { in: 0..23 }

  scope :ordered, -> { order(:position, :id) }

  def self.key(name) = name.to_s.gsub(/[^\p{Han}\p{L}\p{N}@._]/, "").downcase

  def key = self.class.key(name)

  # 每個頻道最後一筆資料、今天收到幾筆、狀態。回傳 [{ channel:, last:, today_count:, status:, label: }]，再加上沒登記的聊天室
  def self.statuses(now = Time.current)
    now = now.in_time_zone(TZ)
    channels = ordered.to_a
    by_room = Hash.new { |h, k| h[k] = [] }
    rooms = MuseRecord.where("payload ? 'room'").where("received_at >= ?", 60.days.ago)
                      .pluck(:id, Arel.sql("payload->>'room'"), :received_at)
    rooms.each { |id, room, at| by_room[key(room)] << [id, at, room] }

    rows = channels.map do |c|
      hits = by_room.delete(c.key) || []
      if c.record_type.present?
        MuseRecord.where(record_type: c.record_type).where("received_at >= ?", 60.days.ago).pluck(:id, :received_at).each { |id, at| hits << [id, at, nil] }
      end
      last_id, last_at = hits.max_by { |_, at| at }
      today_count = hits.count { |_, at| at >= now.beginning_of_day }
      status, label = c.status_for(last_at, now)
      { channel: c, last: last_id && MuseRecord.find_by(id: last_id), last_at: last_at, today_count: today_count, status: status, label: label }
    end
    unknown = by_room.map do |_, hits|
      last_id, last_at, room = hits.max_by { |_, at, _| at }
      { name: room, last: MuseRecord.find_by(id: last_id), last_at: last_at, count: hits.size }
    end
    [rows, unknown]
  end

  # ok 已送／waiting 還沒到時間／missing 該送沒送／idle 有事才送
  def status_for(last_at, now)
    last = last_at&.in_time_zone(TZ)
    case frequency
    when "daily"
      return ["ok", "今天已送"] if last && last >= now.beginning_of_day
      return ["waiting", "今天 #{due_hour}:00 前要送"] if now.hour < due_hour

      ["missing", "今天還沒送"]
    when "weekly"
      return ["ok", "這週已送"] if last && last >= now - 7.days

      ["missing", last ? "超過 7 天沒送" : "從來沒送過"]
    else
      ["idle", last ? "有事才送" : "還沒送過"]
    end
  end
end

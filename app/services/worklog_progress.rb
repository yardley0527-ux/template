# frozen_string_literal: true

# 工作紀錄名單上每位客人處理了沒：同事在今日動態打勾，或從工作紀錄那天起在 CRM 任何地方記過她，都算已處理。
# CRM 記過＝皇冠跟進、吃法表回訪紀錄、已詢問吃法時間（舊客／破萬的「已傳訊息」）、做好或改了吃法表。
# 回傳 { key => { by:, at:, how: } }，key 跟名單的 c[:key] 一樣（IG 或 email）
class WorklogProgress
  TZ = "Asia/Taipei"

  def self.call(records) = new(records).call

  def initialize(records)
    @records = Array(records)
  end

  def call
    entries = @records.flat_map { |r| r.worklog_customers.map { |c| [r, c] } }
    matched = MuseCustomerNote.resolve(entries.map(&:last))
    ids = matched.values.map(&:id).uniq
    since = @records.map { |r| r.worklog_date.in_time_zone(TZ).beginning_of_day }.min
    activity = since ? activity_for(ids, since) : {}

    @records.to_h do |r|
      done = r.payload["crm_done"].is_a?(Hash) ? r.payload["crm_done"] : {}
      start = r.worklog_date.in_time_zone(TZ).beginning_of_day
      progress = r.worklog_customers.each_with_object({}) do |c, out|
        if (d = done[c[:key]])
          out[c[:key]] = { by: d["by"], at: (Time.zone.parse(d["at"].to_s) rescue nil), how: "在今日動態打勾" }
        elsif (cust = matched[c[:key]]) && (a = Array(activity[cust.id]).select { |x| x[:at] >= start }.max_by { |x| x[:at] })
          out[c[:key]] = a
        end
      end
      [r.id, progress]
    end
  end

  private

  def activity_for(ids, since)
    return {} if ids.empty?

    out = Hash.new { |h, k| h[k] = [] }
    CrownFollowUp.where(shopline_customer_id: ids).where("created_at >= ?", since).includes(:user).each do |f|
      out[f.shopline_customer_id] << { by: f.user&.username, at: f.created_at, how: "記了皇冠跟進" }
    end
    EatingFollowUp.where(shopline_customer_id: ids).where("created_at >= ?", since).includes(:user).each do |f|
      out[f.shopline_customer_id] << { by: f.user&.username, at: f.created_at, how: "記了吃法表回訪" }
    end
    CustomerProfile.where(shopline_customer_id: ids).where("eating_asked_at >= ?", since).pluck(:shopline_customer_id, :eating_asked_at).each do |id, at|
      out[id] << { by: nil, at: at, how: "已詢問吃法時間" }
    end
    CustomerEatingSchedule.where(shopline_customer_id: ids).where("updated_at >= ?", since).pluck(:shopline_customer_id, :updated_at).each do |id, at|
      out[id] << { by: nil, at: at, how: "做好／更新了吃法表" }
    end
    out
  end
end

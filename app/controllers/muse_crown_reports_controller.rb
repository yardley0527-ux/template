# frozen_string_literal: true

# 給 aespa 讀的「皇冠跟進日報」（公開端點，不走登入，用 Muse 金鑰；要勾「可查會員」）。
# 同事照 CRM「皇冠會員 → 今天要跟進」傳完私訊、在 CRM 記了跟進／回訪紀錄，aespa 讀這裡就知道今天誰維護了誰。
#
#   GET <網域>/muse/crown_report            → 今天（台灣時間）
#   GET <網域>/muse/crown_report?date=2026-12-28
#   Header：Authorization: Bearer <Muse 帳號金鑰>
class MuseCrownReportsController < ActionController::Base
  include MuseTokenAuth
  skip_forgery_protection
  before_action :require_muse_account!
  before_action :require_member_query_permission!

  TZ = "Asia/Taipei"

  def show
    today = Time.current.in_time_zone(TZ).to_date
    date = params[:date].present? ? (Date.iso8601(params[:date].to_s) rescue nil) : today
    return render(json: { ok: false, error: "date 格式要是 YYYY-MM-DD" }, status: :bad_request) unless date

    q = CrownTodayQueue.new(date)
    range = q.day_range
    crown = CrownMember.current
    follow_ups = CrownFollowUp.where(created_at: range, shopline_customer_id: crown.select(:shopline_customer_id))
                              .includes(:user, :shopline_customer).order(:created_at).to_a
    revisits = EatingFollowUp.where(created_at: range, shopline_customer_id: crown.select(:shopline_customer_id))
                             .includes(:user).order(:created_at).to_a
    ids = (follow_ups.map(&:shopline_customer_id) + revisits.map(&:shopline_customer_id)).uniq
    customers = ShoplineCustomer.where(id: ids).index_by(&:id)
    tiers = CrownMember.where(shopline_customer_id: ids).pluck(:shopline_customer_id, :tier).to_h

    people = ids.map do |id|
      c = customers[id]
      {
        name: c&.full_name,
        ig_account: c&.instagram_account.to_s[%r{(?:instagram\.com/)?@?([A-Za-z0-9._]+)/?\z}, 1],
        tier: CrownMember.tier_name(tiers[id]),
        follow_ups: follow_ups.select { |f| f.shopline_customer_id == id }.map do |f|
          { at: f.created_at.in_time_zone(TZ).strftime("%H:%M"), by: f.user&.username, situation: CrownFollowUp::SITUATIONS[f.situation],
            reply: f.reply.presence, next_step: f.next_step.presence, next_follow_up_on: f.next_follow_up_on&.iso8601 }
        end,
        revisits: revisits.select { |r| r.shopline_customer_id == id }.map do |r|
          { at: r.created_at.in_time_zone(TZ).strftime("%H:%M"), by: r.user&.username, product: r.label || r.product_key,
            usage: r.usage_note.presence, next_step: r.next_step.presence, next_on: r.next_on&.iso8601 }
        end
      }
    end

    render json: {
      ok: true,
      date: date.iso8601,
      summary: {
        processed: people.size,
        still_to_follow_up: (date == today ? q.queue.count : nil),
        no_reply: follow_ups.count { |f| f.situation == "no_reply" },
        ordered: follow_ups.count { |f| f.situation == "ordered" }
      },
      sop_steps: (date == today ? SopDailyReport.call(today) : nil),
      people: people,
      worklogs: worklog_progress,
      sync_status: MuseSyncStatusController.payload.slice(:missing, :unregistered_rooms),
      how_to_report: "請照 sop_steps 的四個步驟回報給 Chloe 今天的維護：每一步做了什麼（status、做了幾位、誰傳了訊息、誰做好吃法表）、還剩誰沒做（still_todo、not_contacted、without_schedule）。步驟一的細節看 people。sop_steps 只有查今天才有。這是同事在 CRM 記的皇冠會員跟進／回訪紀錄。請整理給 Chloe：今天處理了幾位、還剩幾位、每位聊到什麼、誰下單、誰沒回、下次什麼時候再跟進。still_to_follow_up 只有查今天才有。worklogs 是你送進 CRM 的工作紀錄名單，同事處理到第幾位（最近 14 天、還沒全部處理完的）；同事在 CRM 記過這位客人就算已處理，how 寫怎麼處理的。記錄人是 owner 代表同事用共用帳號，請說「同事」，不要說 owner。sync_status.missing 是今天該送進 CRM 卻還沒送的聊天室，要照實跟 Chloe 說，不能說「都同步了」。"
    }
  end

  private

  def require_member_query_permission!
    return if current_muse_account.can_query_members?

    render json: { ok: false, error: "這把金鑰沒有開放查會員，請到 CRM「Muse 帳號管理」勾選「可查會員」" }, status: :forbidden
  end

  # aespa 送進來的工作紀錄名單，同事在 CRM 處理到哪裡（最近 14 天、還沒全部處理完的）
  def worklog_progress
    records = MuseRecord.where(record_type: MuseRecord::WORKLOG).where("received_at >= ?", 14.days.ago).order(received_at: :desc).to_a
    progress = WorklogProgress.call(records)
    records.filter_map do |r|
      customers = r.worklog_customers
      next if customers.empty?

      done = progress[r.id] || {}
      keys = customers.map { |c| c[:key] }
      next if keys.all? { |k| done.key?(k) } && r.worklog_date < Time.current.in_time_zone("Asia/Taipei").to_date

      { id: r.external_id, date: r.worklog_date.iso8601, room: r.payload["room"], title: r.title, total: keys.size,
        done: keys.count { |k| done.key?(k) },
        done_list: keys.select { |k| done.key?(k) }.map { |k| { customer: k, how: done[k][:how], by: done[k][:by], at: done[k][:at]&.in_time_zone("Asia/Taipei")&.iso8601 } },
        not_done: keys.reject { |k| done.key?(k) } }
    end
  end
end

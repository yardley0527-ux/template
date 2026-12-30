# frozen_string_literal: true

# 皇冠會員跟進紀錄：維護人員每聯絡一次記一筆（客人狀況、怎麼回、下一步、下次跟進日期）。
# 每位客人以最新一筆為準：下次跟進日期到了（或從沒跟進過、本月沒達標就會掉級）就出現在「今天要跟進」。
class CrownFollowUp < ApplicationRecord
  SITUATIONS = {
    "running_low" => "快吃完了",
    "stocked"     => "還有很多（買了大組數）",
    "not_started" => "沒開始吃或有疑問",
    "asks_other"  => "主動問別的產品",
    "no_reply"    => "暫時沒回覆",
    "ordered"     => "已下單"
  }.freeze

  # 「暫時沒回覆」最多追兩次：第一次隔 1 個上班日就回看，第二次（上一筆也是沒回覆）才照她自己的補貨週期，不天天追
  FIRST_NO_REPLY_WORKDAYS = 1

  belongs_to :shopline_customer
  belongs_to :user, optional: true

  validates :situation, inclusion: { in: SITUATIONS.keys }
  validates :next_follow_up_on, presence: { message: "請填下次跟進日期" }, unless: :ordered?

  scope :recent_first, -> { order(created_at: :desc, id: :desc) }

  # 每位客人最新一筆
  def self.latest_per_customer
    from(select("DISTINCT ON (shopline_customer_id) crown_follow_ups.*")
           .order(:shopline_customer_id, created_at: :desc, id: :desc), :crown_follow_ups)
  end

  # date 之後第 n 個上班日（跳過週六日）
  def self.workdays_after(date, n)
    d = date
    n.times { d += 1; d += 1 while d.saturday? || d.sunday? }
    d
  end

  # 這次選「暫時沒回覆」要帶入的日期與說明；latest 是她目前最新的一筆紀錄
  def self.no_reply_suggestion(latest, cycle_date, today)
    if latest&.situation == "no_reply"
      [cycle_date, "（第二次沒回：補傳一則關心，之後照她的補貨週期再問，不用再追，可以改）"]
    else
      [workdays_after(today, FIRST_NO_REPLY_WORKDAYS), "（第一次沒回：下一個上班日回看，她回了就回來改，可以改）"]
    end
  end

  RUNNING_LOW_DAYS = 14 # 準備資料裡兩週內吃完或已吃完的品項標橘色

  # 聯絡前系統先判斷要選哪個狀況、私訊要提哪幾款（只看吃完日；聯絡後再依她的回覆改）
  #   橘色（兩週內吃完或已吃完）有任何一款 → 快吃完了，私訊只提橘色那幾款
  #   都還久 → 還有很多
  # 回傳 { situation:, products: [...], text: } 或 nil（沒有可推估的品項）
  def self.judge(runout, today)
    items = Array(runout)
    return nil if items.empty?

    low = items.select { |r| (r[:runout_on] - today).to_i <= RUNNING_LOW_DAYS }
    if low.any?
      names = low.map { |r| r[:label] }.uniq
      { situation: "running_low", products: names,
        text: "快吃完了：#{names.join('、')} 兩週內吃完或已吃完，私訊只提這#{names.size > 1 ? "幾" : "一"}款" }
    else
      { situation: "stocked", products: [],
        text: "還有很多：每款都還要兩週以上才吃完，只關心吃的狀況，不推銷" }
    end
  end

  # 目前最新一筆是「暫時沒回覆」的皇冠會員（等客人回覆），回傳統計與名單用的 [CrownFollowUp]
  #   second：上一筆也是沒回覆（第二次沒回，已改照補貨週期）
  def self.waiting_reply(today)
    latest = latest_per_customer.where(situation: "no_reply")
                                .where(shopline_customer_id: CrownMember.current.select(:shopline_customer_id))
                                .includes(:user, :shopline_customer).order(:next_follow_up_on).to_a
    prev = where(shopline_customer_id: latest.map(&:shopline_customer_id))
           .where.not(id: latest.map(&:id)).recent_first.group_by(&:shopline_customer_id)
    replies = CrownReplyDetector.call(latest)
    rows = latest.map do |f|
      before = prev[f.shopline_customer_id]&.first
      { follow_up: f, second: before&.situation == "no_reply", due: f.next_follow_up_on.present? && f.next_follow_up_on <= today,
        replied: replies[f.shopline_customer_id] }
    end
    # 她回了的排最前面，再來今天要回看，其他照回看日
    rows.sort_by! { |r| [r[:replied] ? 0 : 1, r[:due] ? 0 : 1, r[:follow_up].next_follow_up_on || today] }
    { rows: rows, total: rows.size, replied: rows.count { |r| r[:replied] }, due: rows.count { |r| r[:due] }, waiting: rows.count { |r| !r[:due] },
      first: rows.count { |r| !r[:second] }, second: rows.count { |r| r[:second] } }
  end

  def ordered? = situation == "ordered"
  def situation_label = SITUATIONS[situation]
end

# frozen_string_literal: true

# 皇冠會員跟進紀錄：維護人員每聯絡一次記一筆（客人狀況、怎麼回、下一步、下次跟進日期）。
# 每位客人以最新一筆為準：下次跟進日期到了（或從沒跟進過、本月沒達標就會掉級）就出現在「今天要跟進」。
class CrownFollowUp < ApplicationRecord
  SITUATIONS = {
    "running_low" => "快用完了",
    "stocked"     => "還有很多（買了大組數）",
    "not_started" => "沒開始吃或有疑問",
    "asks_other"  => "主動問別的產品",
    "no_reply"    => "暫時沒回覆",
    "ordered"     => "已下單"
  }.freeze

  # 「暫時沒回覆」最多追兩次：第一次 2 個上班日後再看，第二次（上一筆也是沒回覆）才照她自己的補貨週期，不天天追
  FIRST_NO_REPLY_WORKDAYS = 2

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
      [workdays_after(today, FIRST_NO_REPLY_WORKDAYS), "（第一次沒回：2 個上班日後再看一次，可以改）"]
    end
  end

  def ordered? = situation == "ordered"
  def situation_label = SITUATIONS[situation]
end

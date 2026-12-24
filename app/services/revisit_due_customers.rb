# frozen_string_literal: true

# 回訪日到了（非皇冠）：吃法表回訪紀錄（按品項，取最新一筆）排的下次回訪日已到的客人。
# 皇冠會員到期會自動回到「皇冠會員 → 今天要跟進」，這裡只列其他人（黑卡、金卡、破萬、剛回購的新客）。
# 同事記一筆新的回訪紀錄（排新的日期或不填日期）之後，這位客人就會離開清單。
class RevisitDueCustomers
  Item = Struct.new(:label, :next_on, :usage_note, :next_step, keyword_init: true)
  Row = Struct.new(:customer, :items, keyword_init: true) do
    def next_on = items.map(&:next_on).min
  end

  def self.call(today) = new(today).call

  def initialize(today)
    @today = today
  end

  def call
    crown = CrownMember.current.select(:shopline_customer_id)
    due = EatingFollowUp.latest_per_product.where("next_on <= ?", @today)
                        .where.not(shopline_customer_id: crown).to_a
    return [] if due.empty?

    customers = ShoplineCustomer.where(id: due.map(&:shopline_customer_id).uniq).index_by(&:id)
    due.group_by(&:shopline_customer_id).filter_map do |cid, fus|
      c = customers[cid] or next
      Row.new(customer: c, items: fus.sort_by(&:next_on).map { |f|
        Item.new(label: f.label || f.product_key, next_on: f.next_on, usage_note: f.usage_note, next_step: f.next_step)
      })
    end.sort_by(&:next_on)
  end
end

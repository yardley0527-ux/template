# frozen_string_literal: true

# aespa 記在客人身上的事（例如「Eva 不用 IG，要用官方 LINE 聯絡」）。
# 來源：aespa 送的「工作紀錄」名單裡，每位客人的 crm_note。CRM 收到就記到這位客人身上，
# 客人資料頁、皇冠卡片、破萬名單、回訪名單、今日動態都會顯示。同一份紀錄重送只會更新，不會重複。
class MuseCustomerNote < ApplicationRecord
  belongs_to :muse_record
  belongs_to :shopline_customer, optional: true

  scope :visible, -> { where(hidden_at: nil) }

  # 每位客人要顯示的 aespa 備註（最新的在前）：{ customer_id => [note, ...] }
  def self.for_customers(ids)
    ids = Array(ids).compact.uniq
    return {} if ids.empty?

    visible.where(shopline_customer_id: ids).order(noted_on: :desc, id: :desc).group_by(&:shopline_customer_id)
  end

  # 名單上的客人（IG 或 email）→ CRM 會員：{ key => ShoplineCustomer }
  def self.resolve(customers)
    igs = customers.filter_map { |c| c[:ig] }
    by_ig = Muse::IgMemberMatcher.call(igs).transform_values { |m| m[:customer] }
    emails = customers.filter_map { |c| c[:email] unless c[:ig] && by_ig[c[:ig]] }.uniq
    by_email = emails.empty? ? {} : ShoplineCustomer.where("lower(trim(email)) IN (?)", emails).index_by { |c| ShoplineCustomer.normalize_email(c.email) }
    customers.each_with_object({}) do |c, out|
      cust = (c[:ig] && by_ig[c[:ig]]) || (c[:email] && by_email[c[:email]])
      out[c[:key]] = cust if cust
    end
  end

  def self.sync_from!(record)
    return unless record.record_type == MuseRecord::WORKLOG

    customers = record.worklog_customers.select { |c| c[:crm_note] && c[:key].present? }
    matched = resolve(customers)
    room = record.payload["room"].presence
    keep = customers.map do |c|
      n = find_or_initialize_by(muse_record: record, match_key: c[:key])
      n.update!(note: c[:crm_note], room: room, noted_on: record.worklog_date, shopline_customer_id: matched[c[:key]]&.id)
      c[:key]
    end
    where(muse_record: record).where.not(match_key: keep).delete_all
  end
end

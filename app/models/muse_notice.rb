# Muse 公告：CRM 發給各產品 Muse 的指令／格式調整（/muse_notices 發布）。
# Muse 每天送資料前 GET /muse/notices 讀取，再 POST /muse/notices/ack 回報已收到／已套用／卡住。
# target_account_ids 空陣列＝全部帳號；停用（active=false）後 Muse 就讀不到。
class MuseNotice < ApplicationRecord
  has_many :acks, class_name: "MuseNoticeAck", dependent: :delete_all

  validates :title, :body, presence: true

  scope :active, -> { where(active: true) }
  scope :for_account, ->(account) { where("cardinality(target_account_ids) = 0 OR ? = ANY(target_account_ids)", account.id) }

  def all_accounts?
    target_account_ids.blank?
  end

  # 這則公告要給哪些帳號：全部＝有填 Muse 名字的帳號（已接上的）
  def target_accounts(accounts = MuseAccount.all)
    if all_accounts?
      accounts.select { |a| a.muse_name.present? }
    else
      accounts.select { |a| target_account_ids.include?(a.id) }
    end
  end

  def target_label(accounts = MuseAccount.all)
    all_accounts? ? "全部帳號" : target_accounts(accounts).map(&:product_name).join("、")
  end
end

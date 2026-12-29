# Muse 查會員：IG 帳號 → CRM 會員資料（/muse/members、/muse/members/query 用）。
#
# - IG 比對：去掉 @、instagram 網址、前後空白，不分大小寫；「無／na／no」這類佔位字當作無效
# - 同一個 IG 對到多位顧客（分身）→ 合併成一人：訂單數、消費金額加總；姓名／卡別／聯絡方式取最近有下單的那筆
# - 消費金額＝每張訂單 MAX(total_amount) 加總（total_amount 只在訂單首行）
# - 電話、email、內部備註預設不給（回 null），Render 設 MUSE_SHARE_CONTACT=1 才給
# - 健康標籤一律不給
# - 各產品買了幾瓶（product_summary）＋全能膠囊快速欄位：見 Muse::ProductHistory；單筆查詢另給最近 20 筆訂單（recent_orders）
module Muse
  class MemberLookup
    PLACEHOLDERS = (ManychatSubscriber::PLACEHOLDER_IGS + OrderBrief::Report::IG_JUNK).uniq.freeze
    NORMALIZED_IG_SQL = Muse::IgMemberMatcher::NORMALIZED_IG_SQL
    DEFAULT_LEVEL = "一般會員"

    def self.normalize(raw)
      ig = raw.to_s.strip.sub(%r{\Ahttps?://(www\.)?instagram\.com/}i, "").delete_prefix("@").delete_suffix("/").strip.downcase
      ig if ig.match?(ManychatSubscriber::IG_FORMAT) && !PLACEHOLDERS.include?(ig)
    end

    def self.share_contact?
      ENV["MUSE_SHARE_CONTACT"] == "1"
    end

    # raw_handles: 原始字串陣列。回傳同順序的結果 Hash 陣列
    def self.call(raw_handles, recent_orders: false)
      normalized = raw_handles.map { |raw| [raw, normalize(raw)] }
      handles = normalized.map(&:last).compact.uniq
      members = handles.empty? ? {} : build_members(handles, recent_orders: recent_orders)

      normalized.map do |raw, ig|
        if ig.nil?
          { ig_account: raw.to_s, found: false, error: "IG 帳號格式不正確或是佔位字" }
        elsif (m = members[ig])
          { found: true }.merge(m)
        else
          { ig_account: ig, found: false }
        end
      end
    end

    def self.build_members(handles, recent_orders: false)
      customers = ShoplineCustomer.where("#{NORMALIZED_IG_SQL} IN (:handles)", handles: handles)
                                  .select("shopline_customers.*, #{NORMALIZED_IG_SQL} AS normalized_ig")
                                  .includes(:customer_profile).to_a
      return {} if customers.empty?

      ids = customers.map(&:id)
      per_order = ShoplineOrder.where(shopline_customer_id: ids).where.not(order_number: [nil, ""])
                               .group(:shopline_customer_id, :order_number)
                               .pluck(:shopline_customer_id, Arel.sql("MAX(total_amount)"), Arel.sql("MAX(order_date)"))
      stats = Hash.new { |h, k| h[k] = { orders: 0, spent: 0.to_d, last: nil } }
      per_order.each do |cid, amount, date|
        s = stats[cid]
        s[:orders] += 1
        s[:spent] += amount.to_d
        s[:last] = [s[:last], date].compact.max
      end

      history = Muse::ProductHistory.load(ids)

      notes = MuseCustomerNote.for_customers(ids)
      customers.group_by(&:normalized_ig).transform_values do |list|
        main = list.max_by { |c| [stats[c.id][:last] || Time.at(0), stats[c.id][:orders]] }
        profile = main.customer_profile
        last = list.filter_map { |c| stats[c.id][:last] }.max
        share = share_contact?
        {
          ig_account: main.normalized_ig,
          name: main.full_name.presence,
          level: main.membership_level.presence || DEFAULT_LEVEL,
          phone: share ? main.phone.presence : nil,
          email: share ? main.email.presence : nil,
          total_orders: list.sum { |c| stats[c.id][:orders] },
          total_spent: list.sum { |c| stats[c.id][:spent] }.to_i,
          last_order_at: last&.in_time_zone("Asia/Taipei")&.to_date&.iso8601,
          tags: profile ? (Array(profile.product_tags) + Array(profile.shengting_product_tags)).compact_blank.uniq : [],
          note: share ? profile&.notes.presence : nil,
          merged_customers: list.size,
          aespa_notes: notes.values_at(*list.map(&:id)).flatten.compact.sort_by { |n| -n.noted_on.jd }
                            .map { |n| { note: n.note, noted_on: n.noted_on.iso8601, room: n.room } }
        }.merge(product_fields(list.flat_map { |c| history.fetch(c.id, []) }, recent_orders))
      end
    end

    def self.product_fields(orders, with_recent)
      ph = Muse::ProductHistory.new(orders)
      summary = ph.summary
      fields = ph.capsule_fields(summary).merge(product_summary: summary, order_history_since: Muse::ProductHistory::HISTORY_SINCE)
      fields[:recent_orders] = ph.recent_orders if with_recent
      fields
    end
  end
end

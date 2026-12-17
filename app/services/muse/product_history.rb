# frozen_string_literal: true

# Muse 查會員的「買了幾瓶」：把顧客（含同 IG 分身）的已付款訂單拆成各產品瓶數。
#
# 口徑（跟每日訂單簡報同一套，見 OrderBrief::Report）：
# - 只算 payment_status＝已付款；已退款／未付款／付款失敗都不算。訂單資料沒有「部分退貨」，所以無法扣部分退貨瓶數
# - 瓶數＝品名數字 × quantity：「全能12送1」付費 12、贈品 1；「全能6+1」付費 6、贈品 1
# - 組合品名拆開算：「代謝錠1薑黃2全能2」→ 代謝錠 1、薑黃 2、全能 2；「薑黃6送膠原蛋白1」→ 薑黃付費 6、膠原蛋白贈品 1
# - 同一張單「薑黃3」＋「薑黃3送1」成對重複時只算「送」那行
# - 同一行重複匯入（同單號＋品名＋數量）只算一次
# - 品項金額用該行 checkout_amount（商品小計，未扣整單折扣、購物金、運費）；組合品項依付費瓶數比例分攤
# - 品名看不懂的行：對得到產品的話，該產品瓶數回 null、data_complete＝false（不用金額推算）
# - 每個產品附 purchases：每次購買的日期與瓶數（舊到新），例「2025-08-06 付費 2」「2026-12-07 付費 12＋贈品 1」；品名看不懂的那行不列
# - 訂單資料從 2024/1 開始，更早的購買不在 CRM
module Muse
  class ProductHistory
    PAID = "已付款"
    HISTORY_SINCE = "2024-01-01"
    RECENT_LIMIT = 20
    PREFIX = /\A(?:預購-|Juby專屬開團-|員購賣場-)+/
    TOKEN = /(送)?([^\d+送]+)(\d+)(?:[+送](\d+))?/

    # series => [product_code, product_name, unit]
    PRODUCTS = {
      "全能" => ["complete_capsule", "苼莛維生素B鋅C全能膠囊", "bottle"],
      "代謝錠" => ["metabolic_tablet", "代謝錠", "bottle"],
      "薑黃" => ["turmeric", "薑黃", "bottle"],
      "膠原蛋白" => ["collagen", "膠原蛋白", "box"],
      "美白" => ["whitening", "美白", "bottle"],
      "清纖粉" => ["fiber_powder", "清纖粉", "box"],
      "蝦紅素" => ["astaxanthin", "蝦紅素", "bottle"],
      "PDRN" => ["pdrn", "PDRN", "bottle"],
      "冰晶蕃茄" => ["iced_tomato", "冰晶蕃茄", "bottle"],
      "魚油" => ["fish_oil", "魚油", "bottle"],
      "益生菌" => ["probiotic", "益生菌", "bottle"],
      "私密粉" => ["feminine_powder", "私密粉", "box"],
      "穀胱甘肽" => ["glutathione", "穀胱甘肽", "bottle"],
      "面膜" => ["face_mask", "面膜", "box"],
      "維DK鈣" => ["vitamin_dk_calcium", "維DK鈣", "bottle"],
      "肉鹼" => ["l_carnitine", "肉鹼", "box"]
    }.freeze

    ALIASES = {
      "維維DK鈣" => "維DK鈣", "代謝錠錠" => "代謝錠", "代謝" => "代謝錠", "榖胱甘肽" => "穀胱甘肽",
      "冰晶番茄" => "冰晶蕃茄", "冰晶蕃茄白" => "冰晶蕃茄", "私密處" => "私密粉", "DK鈣" => "維DK鈣", "謝錠" => "代謝錠"
    }.freeze

    CAPSULE = "complete_capsule"

    # 「預購-全能12送1」→ [["全能", 12, 1]]；看不懂回 nil
    def self.parse_line(name)
      base = clean(name)
      parts = []
      pos = 0
      base.scan(TOKEN) do
        m = Regexp.last_match
        return nil unless m.begin(0) == pos

        pos = m.end(0)
        gift_mark, series, n, gift = m.captures
        series = normalize_series(series)
        parts << (gift_mark ? [series, 0, n.to_i] : [series, n.to_i, gift.to_i])
      end
      parts.empty? || pos != base.size ? nil : parts
    end

    # 「Juby專屬開團-代謝錠1+清纖粉2」「全能4代謝錠3盒」「維維DK鈣3全能3-客訂」「穀胱甘肽10送2加送面膜」「代謝錠1全能1膠原蛋白」
    def self.clean(name)
      base = name.to_s.gsub(/\s+/, "").sub(PREFIX, "")
      base = base.sub(/-[^\d]*\z/, "")                  # 結尾備註「-客訂」「-補」
      base = base.gsub(/(?<=\d)[盒瓶罐包組]/, "")          # 數字後的單位
      base = base.gsub(/\+(?=\D)/, "")                    # 「代謝錠1+清纖粉2」的 + 是分隔
      base = base.sub(/加?送([^\d+送]+)\z/) { "送#{Regexp.last_match(1)}1" } # 「加送面膜」＝送 1
      base = "#{base}1" if base.match?(/\d[^\d+送]+\z/)  # 結尾品名沒寫數量＝1
      base
    end

    def self.normalize_series(raw)
      s = raw.to_s.strip
      ALIASES.fetch(s, s)
    end

    def self.product_info(series)
      PRODUCTS[series] || ["other:#{series}", series, "bottle"]
    end

    # 品名看不懂時，猜它屬於哪個產品（只用來標 data_complete＝false）
    def self.guess_series(name)
      base = name.to_s.gsub(/\s+/, "")
      (PRODUCTS.keys + ALIASES.keys).sort_by { |s| -s.length }.find { |s| base.include?(s) }&.then { |s| normalize_series(s) }
    end

    # customer_ids => 已付款訂單（依日期由新到舊），每張 { number:, date:, lines: [{ name:, qty:, amount:, parts: }] }
    def self.load(customer_ids)
      rows = ShoplineOrder.where(shopline_customer_id: customer_ids, payment_status: PAID)
                          .where.not(order_number: [nil, ""])
                          .pluck(:shopline_customer_id, :order_number, :order_date, :product_name, :quantity, :checkout_amount)
      by_customer = Hash.new { |h, k| h[k] = {} }
      seen = Set.new
      rows.each do |cid, number, date, name, qty, amount|
        next unless seen.add?([number, name, qty])

        order = (by_customer[cid][number] ||= { number: number, date: date&.in_time_zone("Asia/Taipei")&.to_date, lines: [] })
        order[:lines] << { name: name.to_s, qty: (qty || 1).to_i, amount: amount.to_d, parts: parse_line(name) }
      end
      by_customer.transform_values { |orders| orders.values.each { |o| drop_paired_lines(o) } }
    end

    # 「薑黃3」＋「薑黃3送1」成對出現時只留「送」那行
    def self.drop_paired_lines(order)
      singles = order[:lines].filter_map { |l| l[:parts] if l[:parts]&.size == 1 }.map(&:first)
      order[:lines].reject! do |l|
        next false unless l[:parts]&.size == 1

        series, n, gift = l[:parts].first
        gift.zero? && n.positive? && singles.any? { |s, n2, g2| s == series && n2 == n && g2.positive? }
      end
    end

    def initialize(orders)
      @orders = orders.sort_by { |o| [o[:date] || Date.new(1900), o[:number]] }.reverse
    end

    def summary
      stats = {}
      incomplete = Set.new
      @orders.each do |order|
        per_order = Hash.new { |h, k| h[k] = { paid: 0, gift: 0, spent: 0.to_d } }
        order[:lines].each do |line|
          if line[:parts].nil?
            (s = self.class.guess_series(line[:name])) && incomplete << s
            next
          end
          allocate(line).each do |series, paid, gift, spent|
            per_order[series][:paid] += paid
            per_order[series][:gift] += gift
            per_order[series][:spent] += spent
          end
        end
        per_order.each do |series, q|
          s = (stats[series] ||= { paid: 0, gift: 0, spent: 0.to_d, orders: 0, first: nil, last: nil, last_paid: 0, last_gift: 0, purchases: [] })
          s[:purchases] << { order_at: order[:date]&.iso8601, paid_quantity: q[:paid], gift_quantity: q[:gift], total_quantity: q[:paid] + q[:gift] }
          s[:paid] += q[:paid]
          s[:gift] += q[:gift]
          s[:spent] += q[:spent]
          s[:orders] += 1
          s[:first] = order[:date] if s[:first].nil? || (order[:date] && order[:date] < s[:first])
          next unless s[:last].nil? # 訂單由新到舊，第一次遇到的就是最後一筆

          s[:last] = order[:date]
          s[:last_paid] = q[:paid]
          s[:last_gift] = q[:gift]
        end
      end
      incomplete.each { |series| stats[series] ||= { paid: 0, gift: 0, spent: 0.to_d, orders: 0, first: nil, last: nil, last_paid: 0, last_gift: 0, purchases: [] } }

      stats.map do |series, s|
        code, name, unit = self.class.product_info(series)
        complete = !incomplete.include?(series)
        {
          product_code: code, product_name: name, unit: unit,
          paid_quantity: complete ? s[:paid] : nil,
          gift_quantity: complete ? s[:gift] : nil,
          total_quantity: complete ? s[:paid] + s[:gift] : nil,
          order_count: s[:orders],
          total_spent: s[:spent].round.to_i,
          first_order_at: s[:first]&.iso8601,
          last_order_at: s[:last]&.iso8601,
          last_order_paid_quantity: s[:last] ? s[:last_paid] : nil,
          last_order_gift_quantity: s[:last] ? s[:last_gift] : nil,
          purchases: s[:purchases].reverse,
          data_complete: complete
        }
      end.sort_by { |p| [p[:product_code] == CAPSULE ? 0 : 1, -(p[:total_quantity] || 0)] }
    end

    # 全能膠囊快速欄位；沒買過回 0，品名看不懂回 null
    def capsule_fields(summary)
      c = summary.find { |p| p[:product_code] == CAPSULE }
      return { complete_capsule_paid_bottles: 0, complete_capsule_gift_bottles: 0, complete_capsule_total_bottles: 0,
               complete_capsule_last_order_bottles: 0, complete_capsule_last_order_at: nil, complete_capsule_purchases: [] } unless c

      last = c[:last_order_paid_quantity] && (c[:last_order_paid_quantity] + c[:last_order_gift_quantity])
      { complete_capsule_paid_bottles: c[:paid_quantity], complete_capsule_gift_bottles: c[:gift_quantity],
        complete_capsule_total_bottles: c[:total_quantity],
        complete_capsule_last_order_bottles: c[:data_complete] ? last : nil,
        complete_capsule_last_order_at: c[:last_order_at],
        complete_capsule_purchases: c[:purchases] }
    end

    def recent_orders
      @orders.first(RECENT_LIMIT).map do |order|
        items = order[:lines].flat_map do |line|
          if line[:parts].nil?
            [{ product_code: nil, product_name: line[:name], unit: nil, paid_quantity: nil, gift_quantity: nil,
               subtotal: line[:amount].round.to_i, line_name: line[:name] }]
          else
            allocate(line).map do |series, paid, gift, spent|
              code, name, unit = self.class.product_info(series)
              { product_code: code, product_name: name, unit: unit, paid_quantity: paid, gift_quantity: gift,
                subtotal: spent.round.to_i, line_name: line[:name] }
            end
          end
        end
        { order_at: order[:date]&.iso8601, status: "paid", items: items }
      end
    end

    private

    # 一行 → [[series, 付費瓶數, 贈品瓶數, 分攤金額]]；金額依付費瓶數比例分攤
    def allocate(line)
      merged = line[:parts].group_by(&:first).map { |series, ps| [series, ps.sum { |p| p[1] }, ps.sum { |p| p[2] }] }
      paid_total = merged.sum { |_, n, _| n }
      merged.each_with_index.map do |(series, n, gift), i|
        share = paid_total.positive? ? line[:amount] * n / paid_total : (i.zero? ? line[:amount] : 0.to_d)
        [series, n * line[:qty], gift * line[:qty], share]
      end
    end
  end
end

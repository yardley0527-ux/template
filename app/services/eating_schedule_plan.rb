# frozen_string_literal: true

# 依客人一天吃幾餐、吃哪些產品，排出一天的補充時間表。
# 劑量照官方圖卡（config/chloe_playbook.yml 的「規格與吃法」）；放哪一個時段照 Chloe 2026-11～12 幫客人排的方式：
#   起床空腹：膠原、益生菌（兩餐的人代謝錠也放這裡）
#   第一餐吃到一半：PDRN、冰晶蕃茄、魚油　／　飯後：全能、肉鹼（這餐要有澱粉）
#   白天那餐飯後：維DK鈣　／　第二餐飯後：蝦紅素　／　最後兩餐飯後：薑黃
#   最後一餐飯前 30 分鐘：清纖粉　／　每餐飯後：代謝錠　／　睡前：私密粉、穀胱甘肽
class EatingSchedulePlan
  def self.meal_of(item, n)
    m = (item || {})["meal"].to_i
    m.between?(1, n) ? m : n
  end

  Entry = Struct.new(:key, :label, :qty, :unit, keyword_init: true)
  Slot = Struct.new(:id, :label, :time, :entries, keyword_init: true)

  # rule: ->(n 餐數, strong 是否加強, exercise) { [[slot, qty], ...] }；slot 例：:wake, [:mid, 1], [:after, 2], [:before, 3]
  RULES = {
    "collagen" => { label: "膠原蛋白", unit: "包",
                    rule: ->(_n, s, _e) { s ? [[:wake, 1], [:bed, 1]] : [[:wake, 1]] },
                    note: "配 500cc 常溫水；粉多，先用約 100cc 水攪開再喝完其餘的水" },
    "probiotic" => { label: "益生菌", unit: "包",
                     rule: ->(_n, s, _e) { s ? [[:wake, 1], [:bed, 1]] : [[:wake, 1]] },
                     note: "固定時間吃最重要；不用配水，可以直接在嘴裡融化" },
    "pdrn" => { label: "PDRN", unit: "顆",
                rule: ->(_n, _s, _e) { [[[:mid, 1], 6]] },
                note: "一天一次、隨餐吃，不能空腹" },
    "iced_tomato" => { label: "冰晶蕃茄", unit: "顆",
                       rule: ->(_n, s, _e) { [[[:mid, 1], s ? "6" : "3–4"]] },
                       note: "白天吃、不要放睡前；脂溶性，要隨餐吃" },
    "fish_oil" => { label: "魚油", unit: "顆",
                    rule: ->(n, s, _e) { s ? [[[:mid, 1], 2], [[:mid, n], 2]] : [[[:mid, 1], 2]] },
                    note: "脂溶性，吃飯吃到一半吃，不要空腹" },
    "omnipotent" => { label: "全能", unit: "顆",
                      rule: ->(_n, s, _e) { [[[:after, 1], s ? 6 : 4]] },
                      note: "白天一次吃完比較不會忘記（也可以分兩餐飯後各一半）；一定要飯後或隨餐，不要空腹" },
    "carnitine" => { label: "肉鹼", unit: "顆",
                     rule: ->(_n, s, e) { e ? [[[:after, 1], 2], [:sport, 1]] : [[[:after, 1], s ? 3 : 2]] },
                     note: "這一餐一定要有澱粉（米飯、地瓜、全麥吐司都可以）" },
    "vitamin_dk_calcium" => { label: "維DK鈣", unit: "顆",
                              rule: ->(n, s, _e) { day = n == 3 ? 2 : 1; s ? [[[:after, day], 4], [[:after, n == 3 ? 3 : 2], 4]] : [[[:after, day], 4]] },
                              note: "白天餐後；一次最多 4 顆，要加強就分兩次吃" },
    "astaxanthin" => { label: "蝦紅素", unit: "顆",
                       rule: ->(_n, s, _e) { [[[:after, 2], s ? 3 : 2]] },
                       note: "脂溶性，吃飯時或飯後，不可以空腹" },
    "turmeric" => { label: "薑黃", unit: "顆",
                    rule: ->(n, s, _e) { [[[:after, n - 1], s ? 3 : 2], [[:after, n], s ? 3 : 2]] },
                    note: "不能空腹，放在有油脂的那餐飯後" },
    "metabolism" => { label: "代謝錠", unit: "顆",
                      rule: ->(n, s, _e) { q = s ? 7 : 5; (1..n).map { |i| [[:after, i], q] } + (n == 2 ? [[:wake, q]] : []) },
                      note: "跟其他保健食品隔 5 分鐘；每次配 500cc 水；一天至少 3 次" },
    "cleanse_powder" => { label: "清纖粉", unit: "包",
                          # o["meal"]：排在哪一餐前（同事問客人哪一餐最油膩、澱粉最多），沒選就排最後一餐
                          rule: ->(n, s, _e, o) { m = meal_of(o, n); s ? [[[:before, m], 1], [[:before, m == n ? n - 1 : n], 1]] : [[[:before, m], 1]] },
                          note: ->(plan, o) { "排在#{plan.meal_name(meal_of(o, plan.meals))}前 15–30 分鐘（她最油膩、澱粉最多的那一餐），配約 300cc 水；吃完才想到就不用補" } },
    "intimate_powder" => { label: "私密粉", unit: "包",
                           rule: ->(_n, s, _e) { s ? [[:wake, 1], [:bed, 1]] : [[:bed, 1]] },
                           note: "空腹吃；睡前吃完，起床喝一大杯水" },
    "glutathione" => { label: "穀胱甘肽", unit: "瓶",
                       rule: ->(_n, _s, _e) { [[:bed, 1]] },
                       note: "睡前喝，跟晚餐隔 2–3 小時；跟私密粉隔 10 分鐘左右" }
  }.freeze

  MEAL_NAMES = { 3 => %w[早餐 午餐 晚餐], 2 => %w[第一餐 第二餐] }.freeze

  # 跟同一時段其他保健食品要隔開的產品：表格拆成下一列「與上一項間隔 N 分鐘」
  SPACED = { "metabolism" => 5 }.freeze
  # 一天至少要吃幾次（少於就提醒同事核對）
  MIN_TIMES = { "metabolism" => 3 }.freeze

  # 產品 DM：public/eating_dm/<key>-1.jpg（DM 正面）、-2.jpg（DM 背面）、-3.jpg（吃法卡）；沒有的檔案就跳過
  #   目前膠原蛋白只有吃法卡、薑黃沒有吃法卡
  def self.dm_images(key)
    %w[1 2 3].filter_map { |n| "/eating_dm/#{key}-#{n}.jpg" if File.exist?(Rails.public_path.join("eating_dm", "#{key}-#{n}.jpg")) }
  end

  # 要附 DM 的產品：[{ key:, label:, images: [...] }]（items 的 "dm" 是 "0" 就不附）
  def dms
    items.filter_map do |it|
      next if it["dm"] == "0"
      imgs = self.class.dm_images(it["key"])
      { key: it["key"], label: RULES[it["key"]][:label], images: imgs } if imgs.any?
    end
  end

  attr_reader :schedule

  def initialize(schedule)
    @schedule = schedule
    @n = [2, 3].include?(schedule.meals_per_day) ? schedule.meals_per_day : 3
  end

  def meal_name(i) = MEAL_NAMES.fetch(@n)[i - 1]
  def meals = @n

  # 客人版表格的每一列 { "when", "time", "what" }：要隔開的產品（代謝錠）拆到下一列
  def rows
    slots.flat_map do |s|
      spaced, rest = s.entries.partition { |e| SPACED.key?(e.key) }
      fmt = ->(es) { es.map { |e| "#{e.label} #{e.qty} #{e.unit}" }.join("、") }
      if spaced.any? && rest.any?
        [{ "when" => s.label, "time" => s.time.to_s, "what" => fmt.(rest) }] +
          spaced.map { |e| { "when" => "與上一項間隔 #{SPACED[e.key]} 分鐘", "time" => "", "what" => fmt.([e]) } }
      else
        [{ "when" => s.label, "time" => s.time.to_s, "what" => fmt.(s.entries) }]
      end
    end
  end

  # 每款產品照規則一天幾次、總量多少（範圍寫法例如 3–4 顆，總量算不出來是 nil）
  def expected
    items.to_h do |it|
      rule = RULES[it["key"]]
      qs = call_rule(rule, it).map(&:last)
      [it["key"], { label: rule[:label], unit: rule[:unit], level: it["level"] == "strong" ? "加強" : "日常",
                    times: qs.size, total: qs.all? { |q| q.to_s.match?(/\A\d+\z/) } ? qs.sum(&:to_i) : nil }]
    end
  end

  # 核對表格（可能被同事改過）跟規則：每款產品表上一天幾次、總量，跟規則不一樣或次數不夠就提醒
  def check(table_rows)
    counted = Hash.new { |h, k| h[k] = { times: 0, total: 0, exact: true } }
    labels = expected.transform_values { |v| v[:label] }
    Array(table_rows).each do |r|
      r["what"].to_s.split(/[、，,]\s*/).each do |w|
        key = labels.find { |_, l| w.strip.start_with?(l) }&.first
        next unless key
        q = w[/\d+(?:\s*[–-]\s*\d+)?/]
        counted[key][:times] += 1
        q&.match?(/\A\d+\z/) ? counted[key][:total] += q.to_i : counted[key][:exact] = false
      end
    end
    expected.map do |key, ex|
      c = counted[key]
      total = c[:exact] ? c[:total] : nil
      msgs = []
      if (min = MIN_TIMES[key]) && c[:times] < min
        msgs << (@n == 2 ? "客人一天吃兩餐，目前排了 #{c[:times]} 次。請依已確認的產品用法核對排程後，再提供給客人。" : "#{ex[:label]}一天至少 #{min} 次，目前排了 #{c[:times]} 次。")
      end
      msgs << "表上一天 #{c[:times]} 次，#{ex[:level]}規則是 #{ex[:times]} 次" if c[:times] != ex[:times]
      msgs << "表上一天共 #{total} #{ex[:unit]}，#{ex[:level]}規則是 #{ex[:total]} #{ex[:unit]}" if total && ex[:total] && total != ex[:total]
      ex.merge(key: key, times_on_table: c[:times], total_on_table: total, warnings: msgs)
    end
  end

  # 有排東西的時段，照一天的順序
  def slots
    order = slot_order
    filled = Hash.new { |h, k| h[k] = [] }
    items.each do |it|
      rule = RULES[it["key"]] or next
      call_rule(rule, it).each do |slot, qty|
        filled[slot] << Entry.new(key: it["key"], label: rule[:label], qty: qty, unit: rule[:unit])
      end
    end
    order.filter_map do |slot|
      next if filled[slot].empty?
      Slot.new(id: slot, label: slot_label(slot), time: slot_time(slot), entries: filled[slot])
    end
  end

  # 每個產品一行：名稱、日常/加強、一天總量、注意事項（含客服補充）
  def notes
    items.filter_map do |it|
      rule = RULES[it["key"]] or next
      note = rule[:note].respond_to?(:call) ? rule[:note].call(self, it) : rule[:note]
      { key: it["key"], label: rule[:label], level: it["level"] == "strong" ? "加強" : "日常",
        note: note, extra: it["note"].presence }
    end
  end

  def items = Array(schedule.items).select { |i| RULES.key?(i["key"]) }.sort_by { |i| RULES.keys.index(i["key"]) }

  private

  def call_rule(rule, it)
    args = [@n, it["level"] == "strong", schedule.exercise]
    rule[:rule].arity == 4 ? rule[:rule].call(*args, it) : rule[:rule].call(*args)
  end

  def slot_order
    [:wake] + (1..@n).flat_map { |i| [[:before, i], [:mid, i], [:after, i]] } + [:sport, :bed]
  end

  def slot_label(slot)
    case slot
    when :wake then "起床空腹"
    when :bed then "睡前"
    when :sport then "運動前"
    else
      kind, i = slot
      "#{meal_name(i)}#{{ before: '前 30 分鐘', mid: '吃到一半', after: '飯後' }[kind]}"
    end
  end

  def slot_time(slot)
    t = schedule.times || {}
    case slot
    when :wake then t["wake"]
    when :bed then t["bed"]
    when :sport then nil
    else t["m#{slot[1]}"]
    end.presence
  end
end

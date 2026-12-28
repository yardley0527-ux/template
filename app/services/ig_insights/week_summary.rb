# 一週總覽最上面的「這週結論」：照當週數字套規則產生，不是人寫的。
# rows：IgInsightsController#load_week 的 @week_rows；sets：{日期 => [StoryBoard::Set]}
module IgInsights
  class WeekSummary
    Result = Struct.new(:headline, :findings, :actions, :caveats, keyword_init: true)

    def initialize(rows:, sets:, days:, ads:)
      @rows = rows
      @sets = sets
      @days = days
      @ads = ads
    end

    def call
      return nil if posted.empty?

      findings = []
      actions = []
      head = []

      top = posted.max_by { |r| first_sum(r) }
      share = total_first.positive? ? (first_sum(top) * 100.0 / total_first).round : nil
      head << "觸及主要靠 #{name(top)}#{"（佔全部首張觸及 #{share}%）" if share}"

      # 1. 觸及最大的帳號：趨勢、張數、點擊、Reels
      line = "#{name(top)}：7 天發了 #{top[:story_days]} 天，平均首張觸及 #{fmt(top[:avg_first])}"
      line += "，粉絲 #{signed(top[:follower_change])}" if top[:follower_change]
      findings << line

      if (run = falling_run(top)) && run.size >= 3
        findings << "#{name(top)} 首張觸及從 #{md(run.first[0])} 起連續 #{run.size - 1} 天往下：#{run.map { |_, v| fmt(v) }.join(' → ')}"
        head << "但從 #{md(run.first[0])} 起連續往下"
        best_day, = top_sets(top).max_by { |_, s| s.first.reach }
        actions << "#{name(top)} 開場參考這週首張最高的 #{md(best_day)}（#{fmt(top_sets(top).to_h[best_day].first.reach)}）那組的第一張"
      end

      if (cmp = card_count_compare(top))
        findings << cmp[:text]
        actions << "#{name(top)} 一組控制在 #{cmp[:range]} 張" if cmp[:prefer_short]
      end

      if top[:clicks].nil?
        findings << "#{name(top)} 的限動沒有連結點擊數字，看不出觸及最大的帳號有沒有帶到單"
        head << "而且沒有點擊數字"
        actions.unshift("#{name(top)} 的限動放連結貼紙，請 Muse 回報點擊，或用總覽的「今晚的專屬連結」追蹤")
      end

      if top[:media].positive? && top[:media_reach] && top[:avg_first].to_i.positive?
        ratio = top[:media_reach].to_f / top[:media] / top[:avg_first]
        if ratio >= 1.5
          findings << "#{name(top)} 貼文／Reels #{top[:media]} 則，一則平均觸及 #{fmt((top[:media_reach].to_f / top[:media]).round)}，是限動首張的 #{ratio.round(1)} 倍"
          actions << "#{name(top)} 多發 Reels：一則觸及約是限動首張的 #{ratio.round(1)} 倍，這週只發了 #{top[:media]} 則"
        end
      end

      # 2. 最會導流的帳號
      traffic = @rows.select { |r| r[:website_clicks].to_i.positive? }.max_by { |r| r[:website_clicks] }
      if traffic && traffic[:key] != top[:key] && top[:website_clicks].to_i.positive?
        times = (traffic[:website_clicks].to_f / top[:website_clicks]).round(1)
        reach_pct = top[:reach].to_i.positive? && traffic[:reach] ? (traffic[:reach] * 100.0 / top[:reach]).round : nil
        if times >= 1.5
          findings << "#{name(traffic)} 最會導流：網站點擊 #{fmt(traffic[:website_clicks])} 次，是 #{name(top)} 的 #{times} 倍#{"，帳號觸及卻只有它的 #{reach_pct}%" if reach_pct}"
        end
      end

      # 3. 發文有沒有斷
      per_day = @days.map { |d| [d, @sets[d].to_a.size] }
      if per_day.size >= 3
        first_cnt = per_day.first[1]
        rest_avg = per_day.drop(1).sum { |_, c| c } / (per_day.size - 1).to_f
        if first_cnt >= 3 && rest_avg <= first_cnt / 2.0
          findings << "#{md(per_day.first[0])} 有 #{first_cnt} 個帳號發限動，之後平均每天只剩 #{rest_avg.round(1)} 個"
          head << "其他帳號 #{md(per_day.first[0])} 之後就斷了"
        end
      end
      rare = @rows.select { |r| r[:story_days].between?(1, 1) }
      findings << "只發了 1 天：#{rare.map { |r| name(r) }.join('、')}" if rare.any?
      none = @rows.select { |r| r[:story_days].zero? }
      findings << "整週沒發限動：#{none.map { |r| name(r) }.join('、')}" if none.any?

      clickers = @rows.reject { |r| r[:key] == top[:key] }.select { |r| r[:clicks].to_i >= 5 }.sort_by { |r| -r[:clicks] }
      if clickers.any?
        findings << "其他帳號有點擊的：#{clickers.map { |r| "#{name(r)} #{r[:clicks]} 次" }.join('、')}"
        others = @rows.reject { |r| r[:key] == top[:key] || clickers.include?(r) }
        actions << "其他帳號集中在有點擊的 #{clickers.map { |r| name(r) }.join('、')}，每天固定發#{"；#{others.size} 個沒點擊的帳號排固定班表或先停" if others.any?}"
      end
      actions << "#{none.map { |r| name(r) }.join('、')} 整週沒發，決定要不要經營" if none.any?

      caveats = ["限動的連結點擊只有 Muse 回報的部分，沒有數字不代表沒人點",
                 "帳號觸及是 7 天每天加起來，同一個人會重複算"]
      caveats << "廣告花費是 CRM 自己抓的 Meta 資料（#{@ads[:days]} 天），可能跟 aespa 週報的數字不同" if @ads[:days].to_i.positive?

      Result.new(headline: "#{head.join('，')}。", findings: findings, actions: actions, caveats: caveats)
    end

    private

    def posted = @posted ||= @rows.select { |r| r[:story_days].positive? }
    def first_sum(r) = top_sets(r).sum { |_, s| s.first.reach }
    def total_first = @total_first ||= posted.sum { |r| first_sum(r) }

    def top_sets(r)
      @top_sets ||= {}
      @top_sets[r[:key]] ||= @days.filter_map { |d| (s = @sets[d].to_a.find { |x| x.key == r[:key] }) && s.first&.reach ? [d, s] : nil }
    end

    # 最後幾天連續往下的那一段（含起點）
    def falling_run(r)
      pts = top_sets(r).map { |d, s| [d, s.first.reach] }
      return nil if pts.size < 3

      run = [pts.last]
      pts.reverse.each_cons(2) { |later, earlier| earlier[1] > later[1] ? run.unshift(earlier) : break }
      run
    end

    # 張數少的組留存比較好嗎（末張 ÷ 首張）
    def card_count_compare(r)
      groups = top_sets(r).map(&:last).select(&:keep_pct).partition { |s| s.cards.size <= 5 }
      short, long = groups
      return nil if short.empty? || long.empty?

      avg = ->(list) { (list.sum(&:keep_pct).to_f / list.size).round }
      diff = avg.(short) - avg.(long)
      return nil if diff.abs < 15

      sizes = short.map { |s| s.cards.size }
      total = short.size + long.size
      note = total < 10 ? "（只有 #{total} 組，先當參考）" : ""
      { prefer_short: diff.positive?, range: "#{sizes.min}～#{sizes.max}",
        text: "#{name(r)} 張數少的留得住：5 張以內的 #{short.size} 組平均留到最後 #{avg.(short)}%，6 張以上的 #{long.size} 組只有 #{avg.(long)}%#{note}" }
    end

    def name(r)
      dup = @rows.count { |x| x[:product] == r[:product] } > 1
      dup ? "#{r[:product]}（@#{r[:key]}）" : r[:product]
    end

    def md(d) = "#{d.month}/#{d.day}"
    def fmt(v) = v.nil? ? "—" : v.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
    def signed(v) = v.negative? ? "-#{fmt(-v)}" : "+#{fmt(v)}"
  end
end

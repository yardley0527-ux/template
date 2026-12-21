# frozen_string_literal: true

module CrownHelper
  # 名字後面的皇冠：只顯示目前等級（💎 鑽石皇冠／👑 黃金皇冠・連續 N 個月），取消的人不顯示
  def crown_badge(member)
    return "".html_safe unless member&.active?

    content_tag(:span, member.label, class: "crown-badge", title: member.tooltip,
                style: "color:#{member.color};font-weight:700;font-size:0.8em;white-space:nowrap;margin-left:4px;")
  end
end

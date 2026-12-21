# frozen_string_literal: true

module CrownHelper
  # 名字後面的皇冠：金色字「👑 連續 N 個月」，滑過顯示達標月份與規則
  def crown_badge(member)
    return "".html_safe unless member

    content_tag(:span, member.label, class: "crown-badge", title: member.tooltip,
                style: "color:#8a6d1f;font-weight:700;font-size:0.8em;white-space:nowrap;margin-left:4px;")
  end
end

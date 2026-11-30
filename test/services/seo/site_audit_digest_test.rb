# frozen_string_literal: true

require "test_helper"

module Seo
  class SiteAuditDigestTest < ActiveSupport::TestCase
    def audit(date, issues:, low_ctr:)
      SeoSiteAudit.create!(site: "yardley", audited_on: date, pages_checked: 10, issues: issues,
                           insights: { "low_ctr" => low_ctr, "titles" => {} })
    end

    def row(page) = { "page" => page, "impressions" => 1000, "ctr" => 0.005, "position" => 8.0 }

    test "上週列過的頁面和沒變的健檢類別只帶一行，新出現的完整列" do
      err = { "type" => "page_error", "url" => "https://www.yardley.tw/pages/a", "title" => "", "detail" => "HTTP 500" }
      old_desc = { "type" => "no_seo_description", "url" => "https://www.yardley.tw/pages/old", "title" => "舊頁", "detail" => nil }
      new_desc = { "type" => "no_seo_description", "url" => "https://www.yardley.tw/pages/new", "title" => "新頁", "detail" => nil }
      audit(Date.new(2026, 11, 20), issues: [err, old_desc], low_ctr: [row("https://www.yardley.tw/blog/posts/old")])
      text = SiteAuditDigest.new(audit(Date.new(2026, 11, 27), issues: [err, old_desc, new_desc],
                                       low_ctr: [row("https://www.yardley.tw/blog/posts/old"), row("https://www.yardley.tw/blog/posts/new")])).message

      assert_includes text, "・/blog/posts/new\n　曝光 1,000"
      assert_includes text, "🔁 上週也列過、還沒改善：old"
      assert_includes text, "🔁 跟上週一樣、還沒修：\n・頁面打不開：1 頁（/pages/a）"
      assert_includes text, "（上週 1，+1）\n・🆕 新頁\n・舊頁"
    end

    test "第一週沒有上週可比，照原本完整列" do
      text = SiteAuditDigest.new(audit(Date.new(2026, 11, 27), issues: [], low_ctr: [row("https://www.yardley.tw/blog/posts/x")])).message
      assert_includes text, "・/blog/posts/x\n　曝光 1,000"
      refute_includes text, "🔁"
    end
  end
end

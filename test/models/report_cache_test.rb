# frozen_string_literal: true

require "test_helper"

class ReportCacheTest < ActiveSupport::TestCase
  test "同一個 stamp 只算一次，stamp 換了才重算；Date／陣列 key 都能存回來" do
    calls = 0
    compute = -> { calls += 1; { today: Date.new(2027, 1, 1), cells: { ["黑卡", "a", "1"] => { n: 3 } } } }
    v1 = ReportCache.fetch("x", "s1") { compute.call }
    v2 = ReportCache.fetch("x", "s1") { compute.call }
    assert_equal 1, calls
    assert_equal v1, v2
    assert_equal 3, v2[:cells][["黑卡", "a", "1"]][:n]
    ReportCache.fetch("x", "s2") { compute.call }
    assert_equal 2, calls
    assert_equal 1, ReportCache.where(name: "x").count
  end
end

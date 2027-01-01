# frozen_string_literal: true

# 很重的報表結果存進資料庫，同一個 stamp（例如「今天＋最後一次匯入」）只算一次。
# 原本用 Rails.cache，但正式站每個 web worker 各自一份、部署就清空，常常每次打開都重算。
#   ReportCache.fetch("member_segments", stamp) { ...算很久的東西... }
class ReportCache < ApplicationRecord
  def self.fetch(name, stamp)
    row = find_by(name: name)
    return Marshal.load(row.payload) if row && row.stamp == stamp # rubocop:disable Security/MarshalLoad -- 只讀自己寫進去的資料

    value = yield
    now = Time.current
    upsert({ name: name, stamp: stamp, payload: Marshal.dump(value), computed_at: now, created_at: now, updated_at: now },
           unique_by: :name)
    value
  end
end

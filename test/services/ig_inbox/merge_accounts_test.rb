require "test_helper"

class IgInboxMergeAccountsTest < ActiveSupport::TestCase
  test "同 key 換新、順序不變、新的加後面、其他不動" do
    current = [
      { key: "chloechao0527", page_id: "p1", ig_user_id: "i1", token: "old1" },
      { key: "shengting.bodyfit", ig_user_id: "i2", token: "sys" },
      { key: "shengting.slim", ig_user_id: "i3", token: "sys" },
    ].to_json
    fresh = [
      { key: "Shengting.Bodyfit", page_id: "p2", ig_user_id: "i2", token: "new2" },
      { key: "shengting.light", page_id: "p4", ig_user_id: "i4", token: "new4" },
    ]
    merged = IgInbox::Client.merge_accounts(current, fresh)
    assert_equal %w[chloechao0527 Shengting.Bodyfit shengting.slim shengting.light], merged.map { |a| a["key"] }
    assert_equal "p2", merged[1]["page_id"]
    assert_equal "old1", merged[0]["token"]
    assert_nil merged[2]["page_id"]
    assert_equal [], IgInbox::Client.merge_accounts(nil, [])
  end
end

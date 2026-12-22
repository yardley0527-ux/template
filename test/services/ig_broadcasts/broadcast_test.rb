# frozen_string_literal: true

require "test_helper"

class IgBroadcastsTest < ActiveSupport::TestCase
  def convo(id, username, reply_text, at, story: true)
    c = IgConversation.create!(account_key: "chloechao0527", conversation_id: id, customer_igsid: "S#{id}", customer_username: username)
    c.ig_messages.create!(message_id: "m#{id}", from_customer: true, text: reply_text, sent_at: at, story_reply: story)
    c.refresh_state!
    c
  end

  def template(parts = [{ "type" => "text", "text" => "團購連結" }, { "type" => "image", "url" => "https://img/x.jpg" }])
    IgBroadcastTemplate.create!(account_key: "chloechao0527", name: "ROOTON", parts: parts)
  end

  def candidates(tpl = nil, **opts)
    IgBroadcasts::Candidates.new(account_key: "chloechao0527", keywords: "+1", since: 48.hours.ago, template: tpl, **opts).call
  end

  test "找出回覆限動 +1 的人：全形、空格都算；超過 24 小時標不能發；一般私訊預設不算" do
    convo("a", "amy", "+1", 1.hour.ago)
    convo("b", "bee", "＋ 1 想要", 2.hours.ago)
    convo("c", "cat", "+1", 30.hours.ago)
    convo("d", "dog", "+1", 1.hour.ago, story: false)
    convo("e", "eel", "好美", 1.hour.ago)

    rows = candidates
    assert_equal %w[amy bee cat], rows.map(&:username)
    assert_equal %i[ready ready expired], rows.map(&:state)
    assert_equal %w[amy bee cat dog], candidates(story_only: false).map(&:username).sort
  end

  test "回 +1 之後已經回過他的人，標出來排在後面" do
    a = convo("a", "amy", "+1", 2.hours.ago)
    a.ig_messages.create!(message_id: "out1", from_customer: false, text: "連結", sent_at: 1.hour.ago)
    convo("b", "bee", "+1", 3.hours.ago)
    rows = candidates
    assert_equal %w[bee amy], rows.map(&:username)
    assert_equal [false, true], rows.map(&:replied)
  end

  test "同一個模板發過的人不再列為可發" do
    tpl = template
    a = convo("a", "amy", "+1", 1.hour.ago)
    b = IgBroadcast.create!(account_key: "chloechao0527", ig_broadcast_template: tpl, template_name: "ROOTON", parts: tpl.parts)
    b.recipients.create!(ig_conversation: a, igsid: a.customer_igsid, status: "sent")
    assert_equal [:sent], candidates(tpl).map(&:state)
    assert_equal [:ready], candidates(template([{ "type" => "text", "text" => "別的" }])).map(&:state)
  end

  test "超過 1000 字在換行處拆開；[圖片] 格子變圖片" do
    long = (["一" * 400] * 3).join("\n")
    chunks = IgBroadcastTemplate.split_text(long)
    assert_equal 2, chunks.size
    assert(chunks.all? { |c| c.length <= 1000 })
    assert_equal long.delete("\n"), chunks.join.delete("\n")

    parts = IgBroadcastTemplate.parts_from_form(["嗨", "", "[圖片] https://img/a.jpg"])
    assert_equal [{ "type" => "text", "text" => "嗨" }, { "type" => "image", "url" => "https://img/a.jpg" }], parts
  end

  class FakeClient
    attr_reader :sent

    def initialize(fail_for: nil)
      @sent = []
      @fail_for = fail_for
    end

    def send_text(igsid, text)
      raise IgInbox::Client::Error, "Meta API 400: blocked" if igsid == @fail_for

      @sent << [igsid, text]
      { "message_id" => "out-#{@sent.size}" }
    end

    def send_image(igsid, url)
      @sent << [igsid, url]
      { "message_id" => "out-#{@sent.size}" }
    end
  end

  test "依序發出每一則、記進對話；失敗和超過 24 小時的標失敗；不會重複發" do
    stub_const_pause do
      tpl = template
      ok = convo("a", "amy", "+1", 1.hour.ago)
      bad = convo("b", "bee", "+1", 1.hour.ago)
      old = convo("c", "cat", "+1", 30.hours.ago)
      b = IgBroadcast.create!(account_key: "chloechao0527", ig_broadcast_template: tpl, template_name: "ROOTON", parts: tpl.parts)
      [ok, bad, old].each { |c| b.recipients.create!(ig_conversation: c, igsid: c.customer_igsid) }

      client = FakeClient.new(fail_for: bad.customer_igsid)
      IgBroadcasts::Sender.call(b, client: client)

      assert_equal [[ok.customer_igsid, "團購連結"], [ok.customer_igsid, "https://img/x.jpg"]], client.sent
      st = b.recipients.order(:id).pluck(:status)
      assert_equal %w[sent failed failed], st
      assert_match "24 小時", b.recipients.find_by(igsid: old.customer_igsid).error
      assert_equal "done", b.reload.status
      assert_equal ["團購連結", "（圖片）"], ok.ig_messages.where(from_customer: false).order(:id).pluck(:text)

      IgBroadcasts::Sender.call(b, client: client)
      assert_equal 2, client.sent.size
    end
  end

  private

  def stub_const_pause
    original = IgBroadcasts::Sender::PAUSE
    IgBroadcasts::Sender.send(:remove_const, :PAUSE)
    IgBroadcasts::Sender.const_set(:PAUSE, 0)
    yield
  ensure
    IgBroadcasts::Sender.send(:remove_const, :PAUSE)
    IgBroadcasts::Sender.const_set(:PAUSE, original)
  end
end

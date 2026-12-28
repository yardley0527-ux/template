# frozen_string_literal: true

require "test_helper"

class MuseAdReportImageTest < ActiveSupport::TestCase
  setup { @account = MuseAccount.create!(product_name: "aespa") }

  def with_fake_upload
    meta = Muse::ImageStore.singleton_class
    orig = Muse::ImageStore.method(:upload)
    cfg = OrderBrief::ImageHost.method(:config)
    calls = []
    meta.send(:define_method, :upload) { |_acct, _kind, src| calls << src; "https://cdn/#{calls.size}.jpg" }
    OrderBrief::ImageHost.singleton_class.send(:define_method, :config) { Struct.new(:cloud_name).new("x") }
    yield calls
  ensure
    meta.send(:define_method, :upload, orig)
    OrderBrief::ImageHost.singleton_class.send(:define_method, :config, cfg)
  end

  def item(url)
    { "type" => "廣告報告", "id" => "w1", "ads" => [{ "ad_name" => "A", "image_url" => url }] }
  end

  test "同一支廣告圖片網址沒換就沿用；換成大圖會重新轉存" do
    with_fake_upload do |calls|
      MuseRecord.ingest!(@account, item("https://meta/small.jpg"))
      MuseRecord.ingest!(@account, item("https://meta/small.jpg"))
      assert_equal 1, calls.size
      MuseRecord.ingest!(@account, item("https://meta/big.jpg"))
      assert_equal ["https://meta/small.jpg", "https://meta/big.jpg"], calls
      assert_equal "https://cdn/2.jpg", MuseRecord.last.payload["ads"].first["crm_image_url"]
    end
  end
end

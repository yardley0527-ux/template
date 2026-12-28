# frozen_string_literal: true

require "securerandom"

# Muse 送來的貼文／限動圖片 → 存到 Cloudinary，網址寫回 payload["crm_image_urls"]，成效頁顯示縮圖。
#
# Muse 可以用兩種方式給圖（IG 貼文／限動才處理）：
#   image_base64 / images_base64：圖片檔本身（base64，可帶 data:image/...;base64, 開頭）——Muse 手上有發文用的原圖時用這個
#   image_url / image_urls：公開網址（IG、Dropbox、Google Drive 分享連結都可以）——IG 的圖片網址幾天後會失效，所以一律轉存
# base64 存完就從 payload 拿掉（不把幾 MB 的文字存在資料庫）。轉存失敗不擋資料，錯誤寫在 payload["crm_image_error"]。
module Muse
  class ImageStore
    FOLDER = "muse_ig"
    TYPES = %w[IG貼文 IG限動].freeze
    MAX_IMAGES = 20

    AD_REPORT = "廣告報告"

    def self.process!(account, item, previous: nil)
      return process_ad_report!(account, item, previous) if (item["type"] || item["record_type"]) == AD_REPORT
      return item unless TYPES.include?(item["type"] || item["record_type"])

      sources = Array(item["image_base64"]) + Array(item["images_base64"])
      urls = (Array(item["image_url"]) + Array(item["image_urls"])).select { |u| u.is_a?(String) && u.match?(%r{\Ahttps?://}i) }
      return item if sources.empty? && urls.empty?

      out = item.except("image_base64", "images_base64")
      return out.merge("crm_image_error" => "CRM 沒設定圖片空間") if OrderBrief::ImageHost.config.cloud_name.blank?

      stored = []
      errors = []
      (sources.map { |b| [:base64, b] } + urls.map { |u| [:url, u] }).first(MAX_IMAGES).each do |kind, src|
        stored << upload(account, kind, src)
      rescue StandardError => e
        errors << "#{kind == :url ? src.to_s.truncate(80) : '圖片檔'}：#{e.message.truncate(120)}"
      end
      previous = Array(item["crm_image_urls"])
      out["crm_image_urls"] = (previous + stored).uniq if stored.any? || previous.any?
      out["crm_image_error"] = errors.join("；") if errors.any?
      out
    end

    # 廣告報告：每支廣告（ads[]）的 image_url / image_base64 轉存成 crm_image_url。
    # 同一份報告重送時，同名廣告而且圖片網址沒換，沿用上次存好的圖，不重複上傳。
    def self.process_ad_report!(account, item, previous)
      ads = item["ads"]
      return item unless ads.is_a?(Array)

      kept = Array(previous.is_a?(Hash) ? previous["ads"] : nil).select { |a| a.is_a?(Hash) && a["crm_image_url"].present? }
                                                                .to_h { |a| [[a["ad_name"].to_s, a["crm_image_src"].to_s], a["crm_image_url"]] }
      configured = OrderBrief::ImageHost.config.cloud_name.present?
      out_ads = ads.first(100).map do |ad|
        next ad unless ad.is_a?(Hash)

        ad = ad.except("image_base64")
        # 同名廣告、圖片來源沒換才沿用上次存好的圖；換了網址（例如改送大圖）就重新轉存
        if (url = kept[[ad["ad_name"].to_s, ad["image_url"].to_s]])
          next ad.merge("crm_image_url" => url, "crm_image_src" => ad["image_url"].to_s)
        end

        b64 = item["ads"].find { |x| x.is_a?(Hash) && x["ad_name"] == ad["ad_name"] }&.dig("image_base64")
        src = b64.present? ? [:base64, b64] : (ad["image_url"].to_s.match?(%r{\Ahttps?://}i) ? [:url, ad["image_url"]] : nil)
        next ad unless src && configured

        ad.merge("crm_image_url" => upload(account, *src), "crm_image_src" => ad["image_url"].to_s)
      rescue StandardError => e
        ad.merge("crm_image_error" => e.message.truncate(120))
      end
      item.merge("ads" => out_ads)
    end

    # 有 API 金鑰就簽名上傳；正式站只有 CLOUDINARY_CLOUD_NAME 時，用頁面上傳圖片同一個未簽名 preset（ml_default）
    UNSIGNED_PRESET = "ml_default"

    def self.upload(account, kind, src)
      config = OrderBrief::ImageHost.config
      file = kind == :base64 ? data_uri(src) : direct_link(src)
      if OrderBrief::ImageHost.configured?
        public_id = "#{FOLDER}/#{account.id}/#{Date.current.iso8601}-#{SecureRandom.hex(8)}"
        Cloudinary::Uploader.upload(file, public_id: public_id, resource_type: "image")["secure_url"]
      else
        Cloudinary::Uploader.unsigned_upload(file, UNSIGNED_PRESET, cloud_name: config.cloud_name, resource_type: "image")["secure_url"]
      end
    end

    # 純 base64 補上 data URI 開頭（Cloudinary 收 data URI）
    def self.data_uri(src)
      s = src.to_s.strip
      s.start_with?("data:") ? s : "data:image/jpeg;base64,#{s.delete("\n")}"
    end

    # Dropbox 分享連結 dl=0 → raw=1；Google Drive 分享連結 → 直接下載網址
    def self.direct_link(url)
      if url.include?("dropbox.com")
        url.sub(/([?&])dl=0/, '\1raw=1').then { |u| u.include?("raw=1") ? u : "#{u}#{u.include?('?') ? '&' : '?'}raw=1" }
      elsif (id = url[%r{drive\.google\.com/file/d/([\w-]+)}, 1] || url[/drive\.google\.com\/open\?id=([\w-]+)/, 1])
        "https://drive.google.com/uc?export=download&id=#{id}"
      else
        url
      end
    end
  end
end

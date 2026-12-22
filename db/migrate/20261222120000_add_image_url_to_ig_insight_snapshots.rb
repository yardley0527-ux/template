class AddImageUrlToIgInsightSnapshots < ActiveRecord::Migration[7.1]
  def change
    # 貼文／限動的縮圖（IG 圖片網址幾天就失效，轉存 Cloudinary 後的網址）
    add_column :ig_insight_snapshots, :image_url, :string
  end
end

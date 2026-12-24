class AddMediaToIgMessages < ActiveRecord::Migration[7.1]
  def change
    # 沒有文字的訊息是什麼：image / video / audio / file / share / sticker / story_mention / unsupported
    add_column :ig_messages, :media_kind, :string
    # 圖片或影片的縮圖網址（Meta 的網址幾天到幾週會失效，失效就只顯示類型）
    add_column :ig_messages, :media_url, :text
    # 分享貼文、影片、檔案的連結
    add_column :ig_messages, :media_link, :text
  end
end

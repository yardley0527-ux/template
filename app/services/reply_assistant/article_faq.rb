# frozen_string_literal: true

module ReplyAssistant
  # 給小編寫文章用的問答：從知識庫挑出適合放進文章常見問題的題目，
  # 拿掉私訊語氣和表情符號，並標出不能直接放進文章的內容。只讀，不改知識庫。
  module ArticleFaq
    TOPICS = %w[吃法與搭配 產品比較 效果多久有感].freeze

    # 價格、活動、訂單只適用當時或單一客人，不放進文章
    SALES_TOPICS = %w[購買與價格 優惠活動 付款分期 購物金折扣碼 到貨寄送 訂單問題 補貨新品].freeze
    SALES_ANSWER = %r{https?://|隱藏賣場|[$＄]\s*\d|\d+\s*元|買.{1,6}送|滿\s*[\d,]+}

    # 舊款美白膠囊含 NMN，跟現在賣的冰晶番茄、亮妍飲不同，不放進文章
    OLD_PRODUCT = /NMN|美白錠|美白膠囊/i
    GLUTATHIONE_DRINK = /亮[妍顏]飲|晚安美白/

    # 「沒錯」「可以的」單獨看沒有內容
    MIN_ANSWER = 8
    GENERIC = /怎麼吃/

    # 這些題目只給看，不能勾選：要營養師或藥師確認
    REVIEW = {
      "懷孕哺乳" => /孕|哺乳|母乳|餵奶|產後|坐月子/,
      "用藥手術" => /吃藥|用藥|服藥|藥物|西藥|中藥|感冒藥|的藥|降.{1,3}藥|處方|抗凝|阿斯匹|類固醇|手術|術前|術後|開刀|剖腹|化療|標靶/,
      "疾病" => /疾病|健檢|慢性|癌|腫瘤|肌瘤|囊腫|纖維瘤|結石|結節|瘜肉|糖尿病|高血壓|三高|甲狀腺|肝炎|腎臟|心臟|洗腎|潰瘍|酒糟|憂鬱|類風濕|子宮|卵巢|多囊/,
      "身體不適" => /過敏|胃不好|胃食道|紅疹|發癢|不舒服|副作用|拉肚子|腹瀉|頭暈|噁心/,
      "小孩" => /小孩|小朋友|兒童|未成年|寶寶|(?<!\d)1?\d ?歲/
    }.freeze

    # 食品不能宣稱的字，改掉才能複製
    CLAIMS = %w[
      治療 治癒 療效 修復 修護 抗發炎 降發炎 消炎 發炎 抗老 逆齡 排毒 解毒 毒素 美白 淡斑 黑色素 變白 痘印
      暗沉 蠟黃 粉刺 痘痘 消除脂肪 脂肪代謝 燃脂 燃燒脂肪 內臟脂肪 降體脂 體脂肪 減肥 減重 瘦身 變瘦 消水腫 膽固醇 血糖 血壓 血管 活血 經痛
      預防 改善 降低 醫療等級 護肝 顧肝 免疫力 荷爾蒙
    ].freeze

    DATE_SUFFIX = /[（(][^（）()]*20\d\d-\d\d[^（）()]*[）)]\s*\z/
    DATE_PREFIX = /\A[（(]20\d\d[^（）()]*時點[）)]\s*/
    NAMES = /(?:哈囉|嗨|hello)?[ ,，]*(?:親愛的|寶貝|妹妹)+[～~!！,， ]*/i
    EMOJI = /[\p{Extended_Pictographic}\u{1F1E6}-\u{1F1FF}\u{1F3FB}-\u{1F3FF}​-‍⃣︎️￼]/

    module_function

    # 回傳 [id, 產品, 主題] ；分批讀，知識庫有變動才重算（不在每次開頁載入上萬則文字）
    def index
      scope = ReplyKnowledgeItem.approved
      Rails.cache.fetch(["article_faq_index/v2", scope.count, scope.maximum(:updated_at)&.to_f], expires_in: 1.day) do
        rows = []
        seen = Set.new
        scope.in_batches(of: 1000) do |batch|
          batch.pluck(:id, :question, :answer).each do |id, question, answer|
            next if sales?(question, answer) || "#{question}#{answer}".match?(OLD_PRODUCT)

            topics = Category.topics(question, answer) & TOPICS
            names = products(question)
            next if topics.empty? || names.empty?

            cleaned = clean_answer(answer)
            # 同一則回答常以不同題目存兩次，只留一則
            next if cleaned.length < MIN_ANSWER || !seen.add?([names, cleaned].hash)

            rows << [id, names, topics, question.match?(GENERIC) ? 1 : 0, answered_on(question).to_s.delete("-").ljust(8, "0").to_i]
          end
        end
        # 單一產品、問得具體的題目最適合放進文章，排前面；同樣的看回答日期，新的在前（產品改過版）
        rows.sort_by { |id, products, _, generic, date| [products.size, generic, -date, -id] }.map { |row| row.first(3) }
      end
    end

    def products(question)
      found = Category.products(question)
      question.match?(GLUTATHIONE_DRINK) ? found | ["穀胱甘肽"] : found
    end

    def sales?(question, answer)
      (Category.topics(question) & SALES_TOPICS).any? || answer.match?(SALES_ANSWER)
    end

    # 題目裡記的回答日期，例如 2026-05-20 或 2026-11；沒記就是 nil
    def answered_on(question)
      question[/20\d\d-\d\d(?:-\d\d)?/]
    end

    def clean_question(text)
      cleaned = text.sub(DATE_SUFFIX, "").sub(DATE_PREFIX, "").gsub(EMOJI, "").squish.sub(/[?？]+\z/, "")
      "#{cleaned}？"
    end

    def clean_answer(text)
      text.gsub(EMOJI, "").gsub(NAMES, "").lines.map(&:squish).reject(&:empty?).join("\n")
    end

    # 問題或答案碰到任何一類就要審稿，答案裡提到孕婦也算
    def review_reasons(question, answer)
      REVIEW.select { |_, pattern| question.match?(pattern) || answer.match?(pattern) }.keys
    end

    def claims(text)
      CLAIMS.select { |word| text.include?(word) }
    end
  end
end

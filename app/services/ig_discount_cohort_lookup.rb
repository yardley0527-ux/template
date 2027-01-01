# frozen_string_literal: true

# 方案 B PR4：全能場 IG 折扣碼使用名單。
#
# 個資處理原則：config/livestream_modules/ig_discount_2026_06_05.yml 只存
# 中繼資料（來源／用途／回顧日期），不含姓名／email 等顧客識別資料——那些
# 原本就存在 OmnipotentAnalysisController::IG_DISCOUNT_CODES（PR4 之前已
# commit 的既有常數），這裡直接讀取，不把 PII 複製進第二個 git 追蹤位置。
class IgDiscountCohortLookup
  # 2027-01-01 從已刪除的 OmnipotentAnalysisController 搬過來（6/5 全能直播 IG 折扣碼名單）
  IG_DISCOUNT_CODES = [
    { code: "ST50",  group: "官方IG折扣碼",  name: "古怡文",             email: "evitaguu@gmail.com",          amount: 29_650, level: "黑卡",   used_at: "2026-06-05 22:00" },
    { code: "ST50",  group: "官方IG折扣碼",  name: "鄭乃嘉",             email: "heroicshoes@hotmail.com",      amount: 18_910, level: "黑卡",   used_at: "2026-06-05 20:40" },
    { code: "ST50",  group: "官方IG折扣碼",  name: "蕭郁璇",             email: "kina11141114@yahoo.com.tw",    amount: 20_790, level: "金卡",   used_at: "2026-06-05 22:35" },
    { code: "ST50",  group: "官方IG折扣碼",  name: "李鈺慧",             email: "amy5237@gmail.com",            amount: 20_470, level: "金卡",   used_at: "2026-06-05 23:55" },
    { code: "ST50",  group: "官方IG折扣碼",  name: "曾楨雯",             email: "jessica7075@gmail.com",        amount: 20_690, level: "銀卡",   used_at: "2026-06-05 23:29" },
    { code: "ST50",  group: "官方IG折扣碼",  name: "weiyuping",          email: "weiwei801204@gmail.com",       amount:  6_250, level: "白卡",   used_at: "2026-06-04 22:05" },
    { code: "ST50",  group: "官方IG折扣碼",  name: "黃楷婷",             email: "renee80118@gmail.com",         amount:  3_450, level: "白卡",   used_at: "2026-06-05 21:57" },
    { code: "ST50",  group: "官方IG折扣碼",  name: "Bridget C.",         email: "bee1814@yahoo.com.tw",         amount: 14_830, level: "新客",   used_at: "2026-06-05 21:12" },
    { code: "ST100", group: "全能IG折扣碼", name: "阿甄",               email: "seeyou78628@gmail.com",        amount: 22_620, level: "黑卡",   used_at: "2026-06-06 00:36" },
    { code: "ST100", group: "全能IG折扣碼", name: "郭盈華",             email: "e3150009@gmail.com",            amount: 20_500, level: "黑卡",   used_at: "2026-06-06 00:01" },
    { code: "ST100", group: "全能IG折扣碼", name: "囍兒",               email: "love05171103@yahoo.com.tw",    amount: 29_600, level: "黑卡",   used_at: "2026-06-05 23:41" },
    { code: "ST100", group: "全能IG折扣碼", name: "Ginny",              email: "fan21963@hotmail.com",          amount: 18_860, level: "黑卡",   used_at: "2026-06-05 21:54" },
    { code: "ST100", group: "全能IG折扣碼", name: "珮茹",               email: "karen.apr16@icloud.com",       amount: 31_240, level: "黑卡",   used_at: "2026-06-05 21:51" },
    { code: "ST100", group: "全能IG折扣碼", name: "Shuhan Chang",       email: "angel_10263@hotmail.com",      amount: 16_860, level: "金卡",   used_at: "2026-06-07 18:35" },
    { code: "ST100", group: "全能IG折扣碼", name: "曾齡億",             email: "a0101bebe@gmail.com",           amount: 20_740, level: "金卡",   used_at: "2026-06-07 12:52" },
    { code: "ST100", group: "全能IG折扣碼", name: "馮嘉瑄",             email: "fcy1979@gmail.com",             amount: 26_300, level: "金卡",   used_at: "2026-06-09 12:43" },
    { code: "ST100", group: "全能IG折扣碼", name: "江美儀",             email: "m172667@yahoo.com.tw",          amount: 29_600, level: "銀卡",   used_at: "2026-06-06 17:53" },
    { code: "ST100", group: "全能IG折扣碼", name: "許靜宜",             email: "vivihsu0923@gmail.com",         amount: 14_980, level: "銀卡",   used_at: "2026-06-06 13:08" },
    { code: "ST100", group: "全能IG折扣碼", name: "曾楨雯",             email: "jessica7075@gmail.com",        amount: 20_690, level: "銀卡",   used_at: "2026-06-05 23:29" },
    { code: "ST100", group: "全能IG折扣碼", name: "謝孟庭",             email: "mtq517783@gmail.com",           amount: 20_420, level: "銀卡",   used_at: "2026-06-05 21:34" },
    { code: "ST100", group: "全能IG折扣碼", name: "陳孟君",             email: "eleanquin@hotmail.com",         amount:  8_300, level: "白卡",   used_at: "2026-06-06 05:13" },
    { code: "ST100", group: "全能IG折扣碼", name: "王嘉雯",             email: "a63281688@yahoo.com.tw",        amount: 20_560, level: "白卡",   used_at: "2026-06-05 23:33" },
    { code: "ST100", group: "全能IG折扣碼", name: "YiHsuan Li",        email: "lemonrabit@gmail.com",           amount: 18_860, level: "白卡",   used_at: "2026-06-05 23:17" },
    { code: "ST100", group: "全能IG折扣碼", name: "林育鈴",             email: "pipibetty0325@gmail.com",       amount: 14_980, level: "白卡",   used_at: "2026-06-05 23:13" },
    { code: "ST100", group: "全能IG折扣碼", name: "楊采潔",             email: "katelovedong@gmail.com",        amount: 29_600, level: "白卡",   used_at: "2026-06-05 21:35" },
    { code: "ST100", group: "全能IG折扣碼", name: "陳佳宜",             email: "spy2609@yahoo.com.tw",          amount:  8_300, level: "一般",   used_at: "2026-06-06 22:40" },
    { code: "ST100", group: "全能IG折扣碼", name: "林千彙",             email: "aaron89092349@gmail.com",       amount: 29_600, level: "一般",   used_at: "2026-06-05 22:01" },
    { code: "ST100", group: "全能IG折扣碼", name: "林于婷",             email: "in35012@yahoo.com.tw",          amount: 29_600, level: "一般",   used_at: "2026-06-05 21:39" },
    { code: "ST100", group: "全能IG折扣碼", name: "廖珮孜",             email: "s06240824@yahoo.com.tw",        amount: 14_980, level: "一般",   used_at: "2026-06-08 14:49" },
  ].freeze

  YAML_PATH = Rails.root.join("config/livestream_modules/ig_discount_2026_06_05.yml")

  class << self
    def event_date
      meta["event_date"]
    end

    def source
      meta["source"]
    end

    def purpose
      meta["purpose"]
    end

    def review_date
      meta["review_date"]
    end

    def entries
      IG_DISCOUNT_CODES.map(&:stringify_keys)
    end

    def review_due?
      review_date.present? && Date.current >= review_date
    end

    private

    def meta
      @meta ||= load_meta
    end

    def load_meta
      return {} unless File.exist?(YAML_PATH)

      YAML.safe_load_file(YAML_PATH, permitted_classes: [Date], aliases: true)
    rescue StandardError
      {}
    end
  end
end

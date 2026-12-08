# frozen_string_literal: true

require "test_helper"

class ArticleFaqsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    role = Role.create!(key: "editor-af", name: "小編")
    role.page_permissions.create!(controller_name: "article_faqs")
    @editor = User.create!(email: "af@test.com", username: "af", password: "password123", role: role)
    sign_in @editor
    @coffee = item("咖啡影響薑黃嗎，可以一起吃嗎（2026-08-15）", "寶貝 間隔大概15到20分鐘💕")
  end

  def item(question, answer, status: "approved")
    ReplyKnowledgeItem.create!(question: question, answer: answer, status: status)
  end

  test "小編看得到整理過的問答，日期、稱呼和表情符號已拿掉" do
    get article_faqs_path(product: "薑黃", topic: "吃法與搭配")
    assert_response :success
    assert_select "input.js-pick[data-question=?][data-answer=?]", "咖啡影響薑黃嗎，可以一起吃嗎？", "間隔大概15到20分鐘"
    newer = item("薑黃和茶要隔多久，飯後嗎（2026-11-01）", "大概隔半小時就可以")
    get article_faqs_path
    assert_equal ["pick-#{newer.id}", "pick-#{@coffee.id}"], css_select(".js-pick").map { |n| n["id"] }
    assert_includes @response.body, "2026-08-15 回答"
    assert_equal "寶貝 間隔大概15到20分鐘💕", @coffee.reload.answer
  end

  test "懷孕、用藥等題目只能看不能勾，答案提到也算" do
    a = item("懷孕可以吃薑黃嗎，怎麼吃", "可以放在早餐飯後吃")
    b = item("薑黃飯後吃嗎", "飯後吃，孕婦也可以")
    get article_faqs_path
    [a, b].each { |i| assert_select "#pick-#{i.id}[disabled]" }
    assert_select "#pick-#{@coffee.id}[disabled]", 0
    assert_includes @response.body, "要先給營養師或藥師確認"
  end

  test "價格活動和已移除的不出現，療效字眼會提醒" do
    price = item("薑黃怎麼吃", "一瓶 $1690 https://example.com")
    promo = item("薑黃優惠活動怎麼搭配", "搭配的活動到月底結束")
    removed = item("薑黃空腹吃嗎", "建議放在飯後再吃", status: "rejected")
    claim = item("薑黃和魚油一起吃", "可以一起吃 抗發炎")
    get article_faqs_path
    [price, promo, removed].each { |i| assert_select "#pick-#{i.id}", 0 }
    assert_select "#pick-#{claim.id}"
    assert_includes @response.body, "選了之後要改掉：抗發炎"
  end

  test "關鍵字都要出現，產品類型可一起篩，一頁 50 題" do
    both = item("魚油可以跟薑黃一起吃嗎", "兩種都放在飯後吃")
    answer_only = item("薑黃飯後多久吃（2026-11-20）", "跟魚油一起放在飯後吃")
    get article_faqs_path(q: "薑黃 魚油")
    assert_equal ["pick-#{both.id}", "pick-#{answer_only.id}"], css_select(".js-pick").map { |n| n["id"] }
    55.times { |n| item("魚油飯後吃 #{n}", "第 #{n} 種放在飯後吃") }
    get article_faqs_path(product: "魚油")
    assert_select ".js-pick", 50
    get article_faqs_path(product: "魚油", page: 99)
    assert_select ".js-pick", 6
  end

  test "太短、重複、舊款美白膠囊不出現，具體問題排在怎麼吃前面" do
    short = item("薑黃飯後吃嗎", "寶貝 沒錯💕")
    old = item("美白膠囊空腹吃嗎", "早上空腹吃三顆就可以了")
    drink = item("亮妍飲睡前多久喝", "睡前三十分鐘喝就可以了")
    copy = item("薑黃咖啡隔多久，飯後嗎", @coffee.answer)
    generic = item("薑黃怎麼吃", "早餐和晚餐飯後各吃一次")
    get article_faqs_path
    [short, old].each { |i| assert_select "#pick-#{i.id}", 0 }
    assert_select "#pick-#{@coffee.id}, #pick-#{copy.id}", 1
    assert_equal "pick-#{generic.id}", css_select(".js-pick").last["id"]
    get article_faqs_path(product: "穀胱甘肽")
    assert_equal ["pick-#{drink.id}"], css_select(".js-pick").map { |n| n["id"] }
  end

  test "沒有權限的人不能開" do
    role = Role.create!(key: "none-af", name: "無")
    sign_in User.create!(email: "none-af@test.com", username: "none_af", password: "password123", role: role)
    get article_faqs_path
    assert_redirected_to root_path
  end
end

class CustomerEditLog < ApplicationRecord
  belongs_to :customer, class_name: "ShoplineCustomer", optional: true
  belongs_to :user, optional: true

  SECTION_LABELS = {
    "notes"       => "備註 / 健康資料",
    "tags"        => "標籤",
    "ambassador"  => "品牌大使",
    "feedback"    => "回饋意見",
    "attention"   => "特殊關注",
    "malicious_return" => "惡意退貨（自動）",
    "negative_tag" => "負向標籤（自動）"
  }.freeze

  FIELD_LABELS = {
    "notes"                       => "備註",
    "health_profile"              => "健康資料",
    "feedback"                    => "回饋意見",
    "special_attention"           => "特殊關注",
    "product_tags"                => "產品偏好",
    "shengting_product_tags"      => "購買過苼莛的產品",
    "health_tags"                 => "健康標籤",
    "brand_ambassador_training"   => "品牌大使培訓",
    "brand_ambassador_blacklisted"=> "大使黑名單",
    "blacklisted"                 => "黑名單",
    "negative_tags"               => "負向標籤",
    "churned"                     => "已流失",
    "churned_products"            => "已流失產品",
    "tracked"                     => "追蹤",
    "tracked_products"            => "追蹤產品",
    "malicious_return_orders"     => "惡意退貨訂單",
    "order"                       => "依據訂單",
    "credit_share"                => "折抵比例"
  }.freeze
end

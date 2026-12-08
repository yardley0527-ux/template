# 文章問答：小編選產品、勾題目、修改後複製，貼進文章的常見問題。只讀知識庫，不會更動。
class ArticleFaqsController < ApplicationController
  PER_PAGE = 50

  def index
    @q = params[:q].to_s.strip
    rows = ReplyAssistant::ArticleFaq.index
    if @q.present?
      # 題目本身就有關鍵字的排前面，只有答案提到的排後面
      in_question = keyword_ids("question")
      anywhere = keyword_ids("question || answer")
      rows = rows.select { |id, _, _| anywhere.include?(id) }.partition { |id, _, _| in_question.include?(id) }.flatten(1)
    end
    @product = params[:product].presence_in(ReplyAssistant::Category::PRODUCTS.keys)
    @topic = params[:topic].presence_in(ReplyAssistant::ArticleFaq::TOPICS)
    by_topic = @topic ? rows.select { |_, _, topics| topics.include?(@topic) } : rows
    by_product = @product ? rows.select { |_, products, _| products.include?(@product) } : rows
    @product_counts = by_topic.flat_map { |_, products, _| products }.tally.sort_by { |_, n| -n }
    @topic_counts = by_product.flat_map { |_, _, topics| topics }.tally
    matched = by_topic & by_product
    @count = matched.size
    @total_pages = [(@count / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @total_pages)
    ids = matched.slice((@page - 1) * PER_PAGE, PER_PAGE).to_a.map(&:first)
    items = ReplyKnowledgeItem.approved.where(id: ids).index_by(&:id)
    @items = ids.filter_map { |id| items[id] }
  end

  private

  # 空白分開的關鍵字都要出現，比對時忽略空白和大小寫；text 只會是上面兩個固定字串
  def keyword_ids(text)
    @q.split.reduce(ReplyKnowledgeItem.approved) do |scope, word|
      scope.where("regexp_replace(lower(#{text}), '[[:space:]]', '', 'g') LIKE ?",
                  "%#{ReplyKnowledgeItem.sanitize_sql_like(word.downcase)}%")
    end.pluck(:id).to_set
  end
end

class Articles::BulkActionService
  pattr_initialize [:articles!, :action!, :value, { skip_invalid: false }]

  def perform
    result = { processed: 0, skipped: 0 }
    articles.find_each do |article|
      changed = case action
                when 'update_status' then update_status(article)
                when 'update_category' then article.update!(category_id: value)
                when 'delete' then article.destroy!
                else raise ArgumentError, "Unknown article action: #{action}"
                end
      result[changed ? :processed : :skipped] += 1
    rescue ActiveRecord::RecordInvalid
      raise unless skip_invalid

      result[:skipped] += 1
    end
    result
  end

  private

  def update_status(article)
    return article.update!(status: value) unless unpublished_edits?(article)

    publish_edits(article) if value == 'published'
  end

  def unpublished_edits?(article)
    article.published? && (!article.draft_title.nil? || !article.draft_content.nil?)
  end

  def publish_edits(article)
    article.update!(
      title: article.draft_title || article.title,
      content: article.draft_content || article.content,
      draft_title: nil,
      draft_content: nil
    )
  end
end

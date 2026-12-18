class DataExports::Conversations::Selection
  def initialize(account:, user:, filters:, payload: [], list_filters: {})
    @account = account
    @user = user
    @filters = filters
    @payload = payload
    @list_filters = list_filters
  end

  def scope
    matching_conversations.except(:includes, :preload, :eager_load).reorder(id: :desc)
  end

  def each_id_batch(size:)
    scope.reselect(:id).find_in_batches(batch_size: size, order: :desc) { |batch| yield batch.map(&:id) }
  end

  private

  def matching_conversations
    return advanced_conversations if @payload.present?
    return list_conversations if @list_filters.present?

    records = ::Conversations::PermissionFilterService.new(@account.conversations, @user, @account).perform
    @filters.reduce(records) { |relation, (key, values)| apply(relation, key, values) }
  end

  def advanced_conversations
    result = ::Conversations::FilterService.new({ payload: @payload }.with_indifferent_access, @user, @account).perform
    result.fetch(:conversations).unscope(:limit, :offset)
  end

  def list_conversations
    previous = Current.account
    Current.account = @account
    ConversationFinder.new(@user, @list_filters.with_indifferent_access).perform[:conversations].unscope(:limit, :offset)
  ensure
    Current.account = previous
  end

  def apply(records, key, values)
    case key
    when 'label_ids' then by_label(records, values)
    when 'assignee_ids' then by_assignee(records, values)
    when 'created_at' then created_between(records, values)
    when 'statuses' then values.map { |status| records.displayed_as(status) }.reduce(&:or)
    else
      column = { 'inbox_ids' => :inbox_id, 'team_ids' => :team_id, 'priorities' => :priority }.fetch(key)
      records.where(column => values)
    end
  end

  def by_label(records, ids)
    selected = records.where(id: label_taggings(@account.labels.where(id: ids.compact)).select(:taggable_id))
    return selected unless ids.include?(nil)

    selected.or(records.where.not(id: label_taggings(@account.labels).select(:taggable_id)))
  end

  def label_taggings(labels)
    tag_ids = ActsAsTaggableOn::Tag.where(name: labels.select(:title)).select(:id)
    ActsAsTaggableOn::Tagging.where(context: 'labels', taggable_type: 'Conversation', tag_id: tag_ids)
  end

  def by_assignee(records, ids)
    selected = records.where(assignee_id: ids.compact)
    ids.include?(nil) ? selected.or(records.queue_unassigned) : selected
  end

  def created_between(records, bounds)
    lower = Time.iso8601(bounds.fetch('gte')) if bounds.key?('gte')
    upper = Time.iso8601(bounds.fetch('lt')) if bounds.key?('lt')
    records.where(created_at: lower...upper)
  end
end

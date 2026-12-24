# Conversations carrying each label of the account, limited to the ones the user can see.
# Labels without any are left out. Returns { label_id => count }.
class Labels::ConversationCountsService
  # Tags are shared by every account and keep the case they were written with.
  LABELS_JOIN = <<~SQL.squish.freeze
    INNER JOIN taggings ON taggings.taggable_id = conversations.id
      AND taggings.taggable_type = 'Conversation' AND taggings.context = 'labels'
    INNER JOIN tags ON tags.id = taggings.tag_id
    INNER JOIN labels ON labels.account_id = conversations.account_id
      AND LOWER(labels.title) = LOWER(tags.name)
  SQL

  pattr_initialize [:account!, :user!]

  def perform
    visible_conversations.joins(LABELS_JOIN).group('labels.id').distinct.count(:id)
  end

  private

  def visible_conversations
    Conversations::PermissionFilterService.new(account.conversations, user, account).perform
  end
end

class Api::V1::Accounts::SearchController < Api::V1::Accounts::BaseController
  def index
    @result = search('all')
  end

  def conversations
    @result = search('Conversation')
  end

  def contacts
    @result = search('Contact')
  end

  def messages
    @result = search('Message')
  end

  def articles
    @result = search('Article')
  end

  private

  def search(search_type)
    SearchService.new(
      current_user: Current.user,
      current_account: Current.account,
      search_type: search_type,
      params: params
    ).perform.tap do |result|
      preload_message_payload(result[:messages]) if result.key?(:messages)
      preload_conversation_payload(result[:conversations]) if result.key?(:conversations)
    end
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def preload_message_payload(results)
    messages = results.to_a
    ActiveRecord::Associations::Preloader.new(records: messages, associations: :conversation).call
    Message.preload_payload(messages, available_records: [Current.account])
  end

  def preload_conversation_payload(results)
    conversations = results.to_a
    ActiveRecord::Associations::Preloader.new(
      records: conversations, associations: [:contact, :inbox, { assignee: :account_users }]
    ).call
    ids = Conversations::MessageSummaryQuery.new(conversations.map(&:id)).first_message_ids
    messages = Message.where(id: ids.compact).to_a
    preload_message_payload(messages)
    @first_search_messages = messages.index_by(&:conversation_id)
  end
end

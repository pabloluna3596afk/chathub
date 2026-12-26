# Shared setup for the silent label learning specs. The embedding provider is replaced by a fake that maps the topic
# words in a text to a direction of the vector, so "same topic" means "close" without any network.
module LabelLearningHelpers
  TOPICS = { 'alpha' => 0, 'beta' => 1, 'gamma' => 2 }.freeze

  def fake_embedding(text)
    vector = Array.new(1536, 0.0)
    index = TOPICS.find { |word, _| text.include?(word) }&.last || 9
    vector[index] = 1.0
    vector[20 + (text.length % 7)] += 0.05
    vector
  end

  def stub_embeddings
    embedding_calls = []
    service = instance_double(Captain::Llm::EmbeddingService)
    allow(service).to receive(:get_embedding) do |text|
      embedding_calls << text
      fake_embedding(text)
    end
    allow(Captain::Llm::EmbeddingService).to receive(:new).and_return(service)
    embedding_calls
  end

  def learning_account(captain: true, labels: %w[label-a label-b])
    account = create(:account)
    account.enable_features!('captain_integration') if captain
    labels.each { |title| create(:label, account: account, title: title) }
    account
  end

  # A conversation with one customer message about `topic`, labelled by `label_titles` (no learning happens here).
  def labelled_conversation(account, topic, label_titles, extra_messages: [])
    @learning_inboxes ||= {}
    inbox = (@learning_inboxes[account.id] ||= create(:inbox, account: account, channel: create(:channel_widget, account: account)))
    contact = create(:contact, account: account)
    contact_inbox = create(:contact_inbox, contact: contact, inbox: inbox)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
    create(:message, account: account, conversation: conversation, inbox: inbox, message_type: :incoming,
                     content: "hola #{topic} #{SecureRandom.hex(2)}")
    extra_messages.each { |attrs| create(:message, { account: account, conversation: conversation, inbox: inbox }.merge(attrs)) }
    conversation.update!(label_list: label_titles) if label_titles.present?
    conversation
  end

  def learn(conversation)
    LabelLearning::Learner.new(conversation).call
    LabelLearning::Example.find_by(conversation_id: conversation.id)
  end
end

RSpec.configure { |config| config.include LabelLearningHelpers }

# Helpers for the proposals shown in the chats (the "Experimental" switch).
module LabelSuggestionHelpers
  # An open, unlabelled chat that is not in the blind holdout (one chat in five never gets a proposal).
  def proposable_chat(account, topic, extra_messages: [])
    chat = labelled_conversation(account, topic, nil, extra_messages: extra_messages)
    chat = labelled_conversation(account, topic, nil, extra_messages: extra_messages) while (chat.id % LabelLearning::Rules::HOLDOUT_EVERY).zero?
    chat
  end

  # An account that has learned `times` chats of each topic, ready to propose.
  def taught_account(mode: 'all', times: 12)
    account = learning_account
    times.times do
      learn(labelled_conversation(account, 'alpha', ['label-a']))
      learn(labelled_conversation(account, 'beta', ['label-b']))
    end
    account.update!(settings: account.settings.merge('label_suggestion_mode' => mode)) if mode
    account
  end
end

RSpec.configure { |config| config.include LabelSuggestionHelpers }

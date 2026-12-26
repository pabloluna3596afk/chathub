require 'rails_helper'

RSpec.describe ConversationFinder do
  let(:account) { learning_account }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:label) { account.labels.first }
  let(:contact) { create(:contact, account: account) }
  let(:page_sizes) { [1, 25] }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  before do
    allow(Llm::Config).to receive(:api_key_configured?).and_return(true)
    allow(Rails).to receive(:cache).and_return(cache)
    account.update!(label_suggestion_mode: 'all')
    Current.account = account
    Current.user = admin
  end

  after { Current.reset }

  %w[all ready].product(%i[default filtered contact]).each do |mode, list|
    it "keeps #{list} list queries constant for one and twenty-five chats in #{mode} mode" do
      account.update!(label_suggestion_mode: mode)
      chats = create_list(:conversation, 25, account: account, contact: contact)
      chats.each do |chat|
        LabelLearning::Suggestion.create!(account: account, conversation: chat, label_id: label.id, calculated_at: Time.current)
      end
      if mode == 'ready'
        vector = fake_embedding('alpha').first(LabelLearning::Rules::DIMENSIONS)
        chats.first(LabelLearning::Rules::MIN_ATTEMPTS).each do |chat|
          LabelLearning::Example.create!(account: account, conversation: chat, embedding: vector, label_ids: [label.id],
                                         learned_at: 1.day.ago, predicted_label_id: label.id, prediction_hit: true)
        end
      end
      # Warm Rails metadata, then use a fresh account for each request size.
      warmup = described_class.new(admin, {})
      warmup.instance_variable_set(:@conversations, account.conversations)
      warmup.send(:conversations_base_query).limit(1).each { |chat| LabelLearning::SuggestionPayload.for(chat) }

      counts = page_sizes.map do |size|
        cache.delete("label_learning:ready:#{account.id}")
        Current.account = Account.find(account.id)
        queries = []
        subscriber = lambda do |*, payload|
          queries << payload[:sql] if payload[:sql].start_with?('SELECT') && payload[:name] != 'SCHEMA'
        end
        ActiveSupport::Notifications.subscribed(subscriber, 'sql.active_record') do
          relation = case list
                     when :default
                       finder = described_class.new(admin, {})
                       finder.instance_variable_set(:@conversations, Current.account.conversations)
                       finder.send(:conversations_base_query)
                     when :filtered
                       Conversations::FilterService.new({}, admin, Current.account).base_relation
                     when :contact
                       controller = Api::V1::Accounts::Contacts::ConversationsController.new
                       controller.instance_variable_set(:@contact, contact)
                       controller.send(:permitted_conversations)
                     end
          relation.where(id: chats.first(size).map(&:id)).each { |chat| expect(LabelLearning::SuggestionPayload.for(chat)).to be_present }
        end
        { total: queries.size, suggestions: queries.count { |sql| sql.match?(/"label_learning_suggestions"|"labels"/) } }
      end

      RSpec.configuration.reporter.message("#{mode} #{list} list SELECTs (1 / 25 chats): #{counts.inspect}")
      expect(counts.last).to eq(counts.first)
    end
  end
end

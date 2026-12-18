require 'rails_helper'

RSpec.describe Captain::ReplySuggestionService do
  subject(:service) { described_class.new(account: account, conversation_display_id: conversation.display_id, user: agent) }

  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:mock_chat) { instance_double(RubyLLM::Chat) }
  let(:system_prompts) { [] }
  let(:answer) { { 'reply_needed' => true, 'reply' => 'Here is how.', 'note_for_agent' => '' } }

  before do
    InstallationConfig.find_or_initialize_by(name: 'CAPTAIN_OPEN_AI_API_KEY').update!(value: 'test-key')
    allow(ChatwootApp).to receive_messages(chatwoot_cloud?: true, advanced_search_allowed?: true)
    account.enable_features!('captain_tasks', 'advanced_search')
    create(:message, conversation: conversation, message_type: :incoming, content: 'How do I export contacts?')

    response = instance_double(RubyLLM::Message, content: answer.to_json, parsed: answer, tokens: RubyLLM::Tokens.new(input: 50, output: 20))
    allow(Llm::Config).to receive(:with_api_key).and_yield(instance_double(RubyLLM::Context, chat: mock_chat))
    allow(mock_chat).to receive_messages(with_tools: mock_chat, after_message: mock_chat, with_thinking: mock_chat, with_schema: mock_chat,
                                         ask: response)
    allow(mock_chat).to receive(:with_instructions) { |prompt| system_prompts << prompt }
  end

  context 'with Captain tasks enabled' do
    it 'offers the past reply search and tells the model how to use past replies' do
      service.perform

      expect(mock_chat).to have_received(:with_tools).with(an_instance_of(Captain::Tools::SearchPastRepliesService))
      expect(system_prompts.first).to include('search_past_replies')
      expect(system_prompts.first).to include('never copy names, contact details')
    end

    it 'searches past replies in the database on a self-hosted installation without OpenSearch' do
      allow(ChatwootApp).to receive_messages(chatwoot_cloud?: false, self_hosted_paid?: true, advanced_search_allowed?: false)
      tool = instance_double(Captain::Tools::SearchPastRepliesService, 'copilot_tool_call_limiter=': nil)
      allow(Captain::Tools::SearchPastRepliesService).to receive(:new)
        .with(account: account, user: agent, conversation: conversation, source: :database, fallback_to_database: true).and_return(tool)

      service.perform

      expect(mock_chat).to have_received(:with_tools).with(tool)
      expect(system_prompts.first).to include('search_past_replies')
    end

    it 'keeps bounded database fallback independent of installation branding' do
      tool = instance_double(Captain::Tools::SearchPastRepliesService, 'copilot_tool_call_limiter=': nil)
      allow(Captain::Tools::SearchPastRepliesService).to receive(:new).and_return(tool)

      service.perform

      expect(Captain::Tools::SearchPastRepliesService).to have_received(:new)
        .with(account: account, user: agent, conversation: conversation, source: :index, fallback_to_database: true)

      allow(ChatwootApp).to receive_messages(chatwoot_cloud?: false, self_hosted_paid?: true, advanced_search_allowed?: true)
      described_class.new(account: account, conversation_display_id: conversation.display_id, user: agent).perform

      expect(Captain::Tools::SearchPastRepliesService).to have_received(:new)
        .with(account: account, user: agent, conversation: conversation, source: :index, fallback_to_database: true).twice
    end
  end

  context 'with approved canned responses' do
    let(:long_answer) { "Open Contacts and click Export. #{'Then follow the remaining steps in the export screen. ' * 3}Final detail." }

    before do
      create(:canned_response, account: account, short_code: 'export-contacts', content: long_answer)
    end

    it 'lists canned responses by name and lets the model read them with a tool instead of pasting them' do
      service.perform

      expect(mock_chat).to have_received(:with_tools).with(an_instance_of(Captain::Tools::GetCannedResponsesService))
      expect(system_prompts.first).to include('get_canned_responses')
      expect(system_prompts.first).to include('- export-contacts: Open Contacts and click Export.')
      expect(system_prompts.first).not_to include('Final detail.')
    end
  end

  context 'when Captain tasks are disabled' do
    before { account.disable_features!('captain_tasks') }

    it 'does not invoke the provider or offer retrieval tools' do
      service.perform

      expect(mock_chat).not_to have_received(:with_tools)
      expect(mock_chat).not_to have_received(:ask)
    end
  end
end

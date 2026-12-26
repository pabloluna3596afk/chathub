require 'rails_helper'

RSpec.describe Captain::SupportTaskRules do
  let(:account) { create(:account) }
  let(:rules) { described_class.new(account) }

  before { stub_request(:get, 'https://api.openai.com/v1/models').to_return(status: 200, body: '{}') }

  def answering_assistant(config = {})
    assistant = create(:captain_assistant, account: account, config: config)
    create(:captain_inbox, captain_assistant: assistant, inbox: create(:inbox, account: account))
    assistant
  end

  describe 'tasks that only need the plan gate captain_tasks' do
    %i[assistant_summary conversation_summary rewrite_message reply_suggestion follow_up].each do |group|
      it "#{group} applies only with captain_tasks" do
        expect(rules.applies?(group)).to be(false)
        account.enable_features!('captain_tasks')
        expect(described_class.new(account).applies?(group)).to be(true)
      end
    end
  end

  describe 'action_classification' do
    it 'needs captain_tasks, the v1 classifier flag and the v1 answer flow' do
      account.enable_features!('captain_tasks')
      expect(described_class.new(account).applies?(:action_classification)).to be(false)
      account.enable_features!('captain_v1_action_classifier')
      expect(described_class.new(account).applies?(:action_classification)).to be(true)
      account.enable_features!('captain_integration_v2')
      expect(described_class.new(account).applies?(:action_classification)).to be(false)
    end
  end

  describe 'audio_transcription' do
    it 'needs both captain_integration and captain_tasks' do
      account.enable_features!('captain_tasks')
      expect(described_class.new(account).applies?(:audio_transcription)).to be(false)
      account.enable_features!('captain_integration')
      expect(described_class.new(account).applies?(:audio_transcription)).to be(true)
    end
  end

  describe 'audio extras' do
    it 'says Captain also listens only when an assistant answers an inbox' do
      expect(rules.extras(:audio_transcription)).to eq(captain: false)
      answering_assistant
      expect(described_class.new(account).extras(:audio_transcription)).to eq(captain: true)
      expect(rules.extras(:rewrite_message)).to eq({})
    end
  end

  describe 'contact_notes (Memories)' do
    it 'applies only when an assistant answering an inbox has Memories on' do
      expect(rules.applies?(:contact_notes)).to be(false)
      create(:captain_assistant, account: account, config: { 'feature_memory' => true })
      expect(described_class.new(account).applies?(:contact_notes)).to be(false)
      answering_assistant('feature_memory' => false)
      expect(described_class.new(account).applies?(:contact_notes)).to be(false)
      answering_assistant('feature_memory' => true)
      expect(described_class.new(account).applies?(:contact_notes)).to be(true)
    end
  end

  describe 'conversation_faq (Conversation FAQs)' do
    it 'applies only when an assistant answering an inbox has them on' do
      answering_assistant('feature_faq' => false)
      expect(rules.applies?(:conversation_faq)).to be(false)
      answering_assistant('feature_faq' => true)
      expect(described_class.new(account).applies?(:conversation_faq)).to be(true)
    end
  end

  describe 'conversation_completion' do
    it 'needs captain_tasks and an answering assistant that closes by evaluating' do
      account.enable_features!('captain_tasks')
      answering_assistant('auto_resolve_mode' => 'disabled')
      expect(described_class.new(account).applies?(:conversation_completion)).to be(false)
      answering_assistant('auto_resolve_mode' => 'legacy')
      expect(described_class.new(account).applies?(:conversation_completion)).to be(false)
      answering_assistant('auto_resolve_mode' => 'evaluated')
      expect(described_class.new(account).applies?(:conversation_completion)).to be(true)
    end

    it 'does not apply without captain_tasks, even in evaluated mode' do
      answering_assistant('auto_resolve_mode' => 'evaluated')
      expect(rules.applies?(:conversation_completion)).to be(false)
    end
  end

  describe 'document_faq_generation' do
    it 'needs captain_integration' do
      expect(rules.applies?(:document_faq_generation)).to be(false)
      account.enable_features!('captain_integration')
      expect(described_class.new(account).applies?(:document_faq_generation)).to be(true)
    end
  end

  describe 'label_suggestion' do
    before { account.enable_features!('captain_tasks') }

    it 'does not apply without the OpenAI integration' do
      expect(described_class.new(account).applies?(:label_suggestion)).to be(false)
    end

    it 'does not apply when the integration has its label switch off' do
      create(:integrations_hook, :openai, account: account, settings: { api_key: 'k', label_suggestion: false })
      expect(described_class.new(account).applies?(:label_suggestion)).to be(false)
    end

    it 'applies with the integration switch on and the plan gate' do
      create(:integrations_hook, :openai, account: account, settings: { api_key: 'k', label_suggestion: true })
      expect(described_class.new(account).applies?(:label_suggestion)).to be(true)
    end

    it 'does not apply with the switch on but without captain_tasks' do
      create(:integrations_hook, :openai, account: account, settings: { api_key: 'k', label_suggestion: true })
      account.disable_features!('captain_tasks')
      expect(described_class.new(account.reload).applies?(:label_suggestion)).to be(false)
    end

    it 'does not apply with the switch on but the own_ai_key plan feature off' do
      create(:integrations_hook, :openai, account: account, settings: { api_key: 'k', label_suggestion: true })
      account.disable_features!('own_ai_key')
      expect(described_class.new(account.reload).applies?(:label_suggestion)).to be(false)
    end
  end

  it 'never applies to a task nothing runs (contact_attributes has no caller) or that is unknown' do
    account.enable_features!('captain_tasks', 'captain_integration')
    expect(described_class.new(account).applies?(:contact_attributes)).to be(false)
    expect(described_class.new(account).applies?(:something_new)).to be(false)
  end
end

require 'rails_helper'
require 'schematist'

RSpec.describe Captain::Llm::LanguageDetectionService do
  let(:account) { create(:account) }
  let(:service) { described_class.new(account: account, text: 'Bonjour') }

  before do
    put_account_on_plan(account, captain_internal_calls: 1)
    allow(account).to receive(:feature_enabled?).and_call_original
    allow(account).to receive(:feature_enabled?).with('captain_tasks').and_return(true)
  end

  it 'sends the text to the language detection schema' do
    expect(service).to receive(:make_api_call).with(
      feature: 'language_detection',
      messages: [hash_including(role: 'system'), { role: 'user', content: 'Bonjour' }],
      schema: Captain::Llm::LanguageDetectionSchema
    ).and_return(message: { 'language' => 'fr' })

    expect(service.language).to eq('fr')
    expect(Captain::Llm::LanguageDetectionSchema.properties.keys).to eq([:verbatim_entities, :translatable_text, :language])
  end

  it 'keeps source message context in the metered task wrapper' do
    conversation = create(:conversation, account: account)
    message = create(:message, account: account, conversation: conversation)
    contextual_service = described_class.new(
      account: account, text: 'Bonjour', conversation_display_id: conversation.display_id, message_id: message.id
    )

    contextual_service.send(:perform_with_usage_context, nil) do
      expect(Llm::UsageContext.current).to include(conversation_id: conversation.id, message_id: message.id)
    end
  end

  it 'returns nil for unknown or missing languages' do
    allow(service).to receive(:perform).and_return(message: { 'language' => 'und' })
    expect(service.language).to be_nil
    allow(service).to receive(:perform).and_return(message: {})
    expect(service.language).to be_nil
  end

  it 'does not mistake a literal address or identifier for translatable prose' do
    allow(service).to receive(:perform).and_return(message: { 'language' => 'fr', 'translatable_text' => '',
                                                              'verbatim_entities' => ['Rue Victor Hugo'] })
    expect(service.detect).to eq(language: nil, translatable: false)
  end

  it 'keeps a message translatable when prose may occur after the detection sample' do
    service = described_class.new(account: account, text: 'a' * 1600)
    allow(service).to receive(:perform).and_return(message: { 'language' => 'und', 'translatable_text' => '' })
    expect(service.detect).to eq(language: nil, translatable: true)
  end

  it 'bounds the analyzed text and separates context from the message without losing usage identifiers' do
    service = described_class.new(account: account, text: 'a' * 1600, context: 'Agent: Earlier reply', conversation_display_id: 42, message_id: 7)
    messages = service.send(:messages)
    expect(messages.last.fetch(:content)).to include('for disambiguation only', 'Agent: Earlier reply', "Message to analyze:\n#{'a' * 1500}")
    expect(messages.last.fetch(:content)).not_to include('a' * 1501)
    expect(service.send(:build_instrumentation_params, 'model', messages)).to include(message_id: 7)
  end

  it 'returns nil and logs when detection fails' do
    allow(service).to receive(:perform).and_return(error: 'unavailable')
    expect(Rails.logger).to receive(:warn).with('[AutoTranslate] language detection failed: unavailable')
    expect(service.language).to be_nil
  end

  it 'reserves and consumes one internal call after a successful detection' do
    allow(service).to receive(:make_api_call).and_return(message: { 'language' => 'fr' })
    expect(account).to receive(:reserve_captain_ai_usage!).with(bucket: :internal, reservation_id: anything).and_return(true)
    expect(account).to receive(:finish_captain_ai_usage!).with(bucket: :internal, reservation_id: anything).and_return(true)

    expect(service.language).to eq('fr')
  end

  it 'releases the internal reservation after a provider error' do
    allow(service).to receive(:make_api_call).and_return(error: 'provider unavailable')
    expect(account).to receive(:reserve_captain_ai_usage!).with(bucket: :internal, reservation_id: anything).and_return(true)
    expect(account).to receive(:release_captain_ai_usage!).with(bucket: :internal, reservation_id: anything).and_return(true)
    expect(account).not_to receive(:finish_captain_ai_usage!)

    expect(service.language).to be_nil
  end
end

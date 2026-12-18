require 'rails_helper'
require 'google/cloud/errors'

RSpec.describe Captain::Conversation::TranslatorService do
  let(:account) { create(:account) }
  let(:service) { described_class.new(account: account, conversation_display_id: 17) }

  it 'uses Captain to translate and detect language' do
    translation = instance_double(Captain::Llm::MessageTranslationService, perform: { message: 'Hola' })
    detection = instance_double(Captain::Llm::LanguageDetectionService, failed?: false, detect: { language: 'es', translatable: true })
    service = described_class.new(account: account, conversation_display_id: 17, message_id: 42)
    expect(Captain::Llm::MessageTranslationService).to receive(:new).with(
      account: account, text: 'Hello', target_language: 'es', conversation_display_id: 17, message_id: 42
    ).and_return(translation)
    expect(Captain::Llm::LanguageDetectionService).to receive(:new).with(
      account: account, text: 'Hola', conversation_display_id: 17, message_id: 42, context: nil
    ).and_return(detection)

    expect(service.translate('Hello', 'es')).to eq('Hola')
    expect(service.language('Hola')).to eq('es')
  end

  it 'uses Google Translate when configured' do
    allow(account).to receive(:translation_service).and_return('google_translate')
    google = instance_double(Integrations::GoogleTranslate::ProcessorService, translate: 'Hola', detect: 'es')
    expect(Integrations::GoogleTranslate::ProcessorService).to receive(:new).with(hook: account.google_translate_hook).and_return(google)

    expect(service.translate('Hello', 'es')).to eq('Hola')
    expect(service.language('Hola')).to eq('es')
  end

  it 'uses only earlier public conversation context and bounds each excerpt' do
    conversation = create(:conversation, account: account)
    create(:message, account: account, conversation: conversation, content: 'earlier message')
    create(:message, account: account, conversation: conversation, private: true, content: 'internal password')
    create(:message, account: account, conversation: conversation, content: 'x' * 300)
    current = create(:message, account: account, conversation: conversation, content: 'current message')
    create(:message, account: account, conversation: conversation, content: 'later message')
    context = service.recent_context(conversation, before_message: current)
    expect(context).to include('earlier message')
    expect(context).not_to include('internal password', 'current message', 'later message', 'x' * 201)
  end

  it 'returns nil and logs Google API errors' do
    allow(account).to receive(:translation_service).and_return('google_translate')
    google = instance_double(Integrations::GoogleTranslate::ProcessorService)
    allow(Integrations::GoogleTranslate::ProcessorService).to receive(:new).and_return(google)
    allow(google).to receive(:translate).and_raise(Google::Cloud::Error, 'offline')
    allow(google).to receive(:detect).and_raise(Google::Cloud::Error, 'offline')
    expect(Rails.logger).to receive(:warn).with('[AutoTranslate] Google translation failed: Google::Cloud::Error')
    expect(Rails.logger).to receive(:warn).with('[AutoTranslate] Google language detection failed: Google::Cloud::Error')

    expect(service.translate('Hello', 'es')).to be_nil
    expect(service.language('Hello')).to be_nil
  end

  it 'returns no translation or language for a broken Google key without reporting customer credentials' do
    allow(account).to receive(:translation_service).and_return('google_translate')
    allow(Integrations::GoogleTranslate::ProcessorService).to receive(:new).and_raise(OpenSSL::PKey::PKeyError)
    expect(ChatwootExceptionTracker).not_to receive(:new)

    expect(service.language('Hello')).to be_nil
    expect(service.translate('Hello', 'es')).to be_nil
    expect(service.failed?).to be(true)
  end
end

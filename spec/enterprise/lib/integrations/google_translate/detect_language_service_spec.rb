require 'rails_helper'
require 'google/cloud/translate/v3'

RSpec.describe Integrations::GoogleTranslate::DetectLanguageService do
  let(:account) { create(:account, auto_translate: true, translation_provider: 'captain') }
  let(:message) { create(:message, account: account, content: 'muchas muchas gracias') }
  let(:hook) { create(:integrations_hook, :google_translate, account: account) }
  let(:client) { instance_double(Google::Cloud::Translate::V3::TranslationService::Client) }

  before do
    account.enable_features!('auto_translate', 'captain_tasks', 'conversation_auto_translate')
    allow(Integrations::GoogleTranslate::CredentialsValidator).to receive(:valid?).and_return(true)
    allow(Integrations::GoogleTranslate::Client).to receive(:build).and_return(client)
    allow(client).to receive(:detect_language).and_return(
      Google::Cloud::Translate::V3::DetectLanguageResponse.new(languages: [{ language_code: 'es', confidence: 0.7 }])
    )
  end

  it 'leaves language detection to Captain without consuming Google calls or saving its guess' do
    described_class.new(hook: hook, message: message).perform
    expect(client).not_to have_received(:detect_language)
    expect(message.conversation.reload.language).to be_nil
  end

  it 'keeps Google detection when the conversation disables Captain translation' do
    message.conversation.update!(auto_translate_disabled: true)
    described_class.new(hook: hook, message: message).perform
    expect(client).to have_received(:detect_language)
    expect(message.conversation.reload.language).to eq('es')
  end

  it 'keeps Google detection when the account selects Google as its translation provider' do
    account.update!(translation_provider: 'google_translate')
    described_class.new(hook: hook, message: message).perform
    expect(client).to have_received(:detect_language)
    expect(message.conversation.reload.language).to eq('es')
  end
end

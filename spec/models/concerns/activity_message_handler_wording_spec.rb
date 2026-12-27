require 'rails_helper'

RSpec.describe ActivityMessageHandler do
  let(:account) { create(:account, locale: 'es', settings: { 'resolved_label_key' => 'sold' }) }
  let(:actor) { create(:user, account: account, name: 'Ana Ruiz') }
  let(:conversation) { create(:conversation, account: account, status: :open) }
  let(:payloads) { [] }

  before do
    conversation
    Current.user = actor
    allow(Conversations::ActivityMessageJob).to receive(:perform_later) { |_record, params, *_rest| payloads << params }
  end

  after { Current.reset }

  it 'uses resuelta for an agent and keeps the resolved event' do
    conversation.resolved!

    expect(payloads.last[:content]).to eq('La conversación fue marcada como resuelta por Ana Ruiz')
    expect(payloads.last.dig(:content_attributes, :activity)).to include(status: 'resolved', previous_status: 'open')
    expect(account.reload.settings['resolved_label_key']).to eq('sold')
  end

  it 'uses the normal English activity wording' do
    account.update!(locale: 'en')
    conversation.resolved!

    expect(payloads.last[:content]).to eq('Conversation was marked resolved by Ana Ruiz')
  end

  it 'uses resuelta when the contact resolves the conversation' do
    Current.user = nil
    Current.contact = conversation.contact
    conversation.resolved!

    expect(payloads.last[:content]).to eq("La conversación fue resuelta por #{conversation.contact.name.capitalize}")
  end

  it 'uses resuelta for the inactivity activity' do
    Current.user = nil
    conversation.resolved!

    expect(payloads.last[:content]).to include('marcada como resuelta por el sistema')
    expect(payloads.last[:content]).not_to include('vendida')
  end

  it 'uses resuelta for an automation without changing the recorded source' do
    rule = create(:automation_rule, account: account)
    Current.executed_by = rule
    conversation.resolved!

    expect(payloads.last[:content]).to include('marcada como resuelta')
    expect(payloads.last[:content_attributes]).to include(MessageSourceAttributes.for_automation(rule))
    expect(conversation.reload.status).to eq('resolved')
  end
end

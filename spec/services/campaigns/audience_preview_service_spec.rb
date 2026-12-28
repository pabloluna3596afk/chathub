require 'rails_helper'

RSpec.describe Campaigns::AudiencePreviewService do
  let(:account) { create(:account) }
  let(:inbox) { create(:channel_sms, account: account).inbox }
  let(:audience_label) { create(:label, account: account, title: 'audience') }
  let(:conversation_label) { create(:label, account: account, title: 'conversation-only') }
  let(:contact) { create(:contact, account: account, phone_number: '+593989990101') }
  let(:other_contact) { create(:contact, account: account, phone_number: '+593989990102') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:other_conversation) { create(:conversation, account: account, inbox: inbox, contact: other_contact) }

  before do
    contact.update_labels([audience_label.title])
    conversation.update_labels([conversation_label.title])
    other_conversation.update_labels([audience_label.title])
  end

  it 'counts contact labels without including matching conversation labels' do
    preview = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id, type: 'Label' }]).perform

    expect(preview).to eq(total: 1, with_phone: 1, eligible: 1)
    expect(other_contact.reload.label_list).to be_empty
    expect(conversation.reload.label_list).to eq([conversation_label.title])
  end

  it 'returns no audience for a label assigned only to a conversation' do
    preview = described_class.new(account: account, inbox: inbox, audience: [{ id: conversation_label.id, type: 'Label' }]).perform

    expect(preview).to eq(total: 0, with_phone: 0, eligible: 0)
    expect(contact.reload.label_list).to eq([audience_label.title])
  end

  it 'previews one audience contact and counts unresolved values using the delivery processor' do
    contact.update!(name: 'Ana', email: 'ana@example.com')
    other_contact.update!(name: 'Luis', email: nil)
    other_contact.update_labels([audience_label.title])
    params = { 'processed_params' => { 'body' => { 'name' => '{{ contact.name }}', 'email' => '{{ contact.email }}' } } }

    preview = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params).perform

    expect(preview[:template_preview]).to eq(
      skipped: 1, contact: { id: contact.id, name: 'Ana' }, processed_params: { 'body' => { 'name' => 'Ana', 'email' => 'ana@example.com' } }
    )
    expect(params.dig('processed_params', 'body', 'name')).to eq('{{ contact.name }}')
  end

  it 'checks missing values across the audience including phone-less contacts but excludes other accounts' do
    contact.update!(phone_number: nil, email: nil)
    outsider = create(:contact, email: nil)
    outsider.update_labels([audience_label.title])
    params = { 'processed_params' => { 'body' => { 'email' => '{{ contact.email }}' } } }

    preview = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params).perform

    expect(preview[:template_preview]).to eq(skipped: 1, contact: nil, processed_params: nil)
  end

  it 'uses the saved campaign sender when previewing an existing campaign' do
    sender = create(:user, account: account, name: 'Sender Name')
    campaign = create(:campaign, account: account, inbox: inbox, sender: sender)
    params = { 'processed_params' => { 'body' => { 'sender' => '{{ agent.name }}' } } }

    preview = described_class.new(
      account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params, campaign: campaign
    ).perform

    expect(preview.dig(:template_preview, :processed_params, 'body', 'sender')).to eq('Sender Name')
    expect(preview.dig(:template_preview, :skipped)).to eq(0)
  end
end

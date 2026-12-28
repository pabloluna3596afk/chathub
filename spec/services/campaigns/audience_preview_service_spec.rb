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
end

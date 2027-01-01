require 'rails_helper'

RSpec.describe Captain::Conversation::MessageHistoryBuilderService do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:other) { create(:conversation, account: account, contact: contact, inbox: conversation.inbox) }

  it 'keeps two conversations of one contact separate' do
    create(:message, account: account, conversation: conversation, message_type: :incoming, content: 'First topic')
    create(:message, account: account, conversation: other, message_type: :incoming, content: 'Second topic')

    expect(described_class.new(conversation: conversation).perform).to eq([{ role: 'user', content: 'First topic' }])
    expect(described_class.new(conversation: other).perform).to eq([{ role: 'user', content: 'Second topic' }])
  end

  it 'keeps conversation histories separate after merging contacts' do
    mergee = create(:contact, account: account)
    other.update!(contact: mergee)
    create(:message, account: account, conversation: conversation, message_type: :incoming, content: 'Base topic')
    create(:message, account: account, conversation: other, message_type: :incoming, content: 'Merged topic')

    ContactMergeAction.new(account: account, base_contact: contact, mergee_contact: mergee).perform

    expect(other.reload.contact_id).to eq(contact.id)
    expect(described_class.new(conversation: conversation.reload).perform).to eq([{ role: 'user', content: 'Base topic' }])
    expect(described_class.new(conversation: other).perform).to eq([{ role: 'user', content: 'Merged topic' }])
  end

  it 'rejects a merge across accounts' do
    foreign_contact = create(:contact)
    action = ContactMergeAction.new(account: account, base_contact: contact, mergee_contact: foreign_contact)

    expect { action.perform }.to raise_error(StandardError, 'contact does not belong to the account')
    expect(Contact.exists?(foreign_contact.id)).to be(true)
  end

  it 'does not include attachments from another conversation' do
    create(:message, account: account, conversation: conversation, message_type: :incoming, content: 'Current topic')
    message = create(:message, account: account, conversation: other, message_type: :incoming, content: 'Other topic')
    message.attachments.create!(account: account, file_type: :image, external_url: 'https://example.com/other-photo.png')

    expect(described_class.new(conversation: conversation).perform).to eq([{ role: 'user', content: 'Current topic' }])
  end

  it 'does not follow a quoted message reference into another conversation' do
    quoted = create(:message, account: account, conversation: other, message_type: :incoming, content: 'Other quoted topic')
    create(:message, account: account, conversation: conversation, message_type: :incoming, content: 'Current topic',
                     content_attributes: { in_reply_to: quoted.id })

    expect(described_class.new(conversation: conversation).perform).to eq([{ role: 'user', content: 'Current topic' }])
  end
end

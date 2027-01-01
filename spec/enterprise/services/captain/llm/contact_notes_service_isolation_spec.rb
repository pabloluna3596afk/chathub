require 'rails_helper'

RSpec.describe Captain::Llm::ContactNotesService do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:assistant) { create(:captain_assistant, account: account) }

  it 'reads only notes of the current contact' do
    contact.notes.create!(content: 'Current contact preference')
    other = create(:contact, account: account)
    other.notes.create!(content: 'Other contact preference')

    source = described_class.new(assistant, conversation).send(:content)

    expect(source).to include('Current contact preference')
    expect(source).not_to include('Other contact preference')
  end

  it 'does not use private conversation notes as memory source' do
    create(:message, account: account, conversation: conversation, message_type: :incoming, content: 'Customer topic')
    create(:message, account: account, conversation: conversation, message_type: :outgoing, private: true, content: 'Private team annotation')

    source = described_class.new(assistant, conversation).send(:content)

    expect(source).to include('Customer topic')
    expect(source).not_to include('Private team annotation')
  end
end

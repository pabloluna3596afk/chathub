require 'rails_helper'

RSpec.describe Conversations::Closure do
  let(:account) { create(:account, settings: { conversation_required_attributes: ['total'] }) }
  let(:conversation) { create(:conversation, account: account) }

  it 'leaves the conversation open and records a blocked transition without executing side effects' do
    expect { |block| expect(described_class.perform(conversation, &block)).to be false }.not_to yield_control
    expect(conversation.reload).to be_open
    expect(conversation.messages.where(private: true).last.content_attributes['closure_blocked']).to include('missing_attribute:total')
  end

  it 'executes side effects only after a successful transition' do
    conversation.update!(custom_attributes: { total: 20 })
    expect { |block| described_class.perform(conversation, &block) }.to yield_control
    expect(conversation.reload).to be_resolved
    expect { |block| expect(described_class.perform(conversation, &block)).to be_nil }.not_to yield_control
  end

  it 'does not hide unrelated validation errors' do
    conversation.update!(custom_attributes: { total: 20 })
    allow(conversation).to receive(:resolved!).and_raise(ActiveRecord::RecordInvalid.new(conversation.contact))
    expect { described_class.perform(conversation) }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it 'restores the in-memory status when the channel cannot receive a private audit note' do
    conversation.update!(additional_attributes: { type: 'tweet' })

    expect(described_class.perform(conversation)).to be false

    expect(conversation).to be_open
    expect(conversation).not_to be_changed
    expect(conversation.messages.where(private: true)).to be_empty
  end

  it 'does not count its own audit note as the required reason for closing' do
    account.update!(settings: { business_rules: [{
                      id: 'reason', type: 'require_reason_on_status', enabled: true,
                      config: { statuses: ['resolved'], require_private_note: true }
                    }] })

    expect(described_class.perform(conversation)).to be false
    expect(described_class.perform(conversation)).to be false
    expect(conversation.reload).to be_open

    create(:message, conversation: conversation, account: account, private: true, message_type: :outgoing,
                     sender: create(:user, account: account), content: 'Reason supplied by an agent')

    expect(described_class.perform(conversation)).to be true
    expect(conversation.reload).to be_resolved
  end
end

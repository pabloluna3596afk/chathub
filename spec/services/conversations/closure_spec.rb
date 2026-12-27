require 'rails_helper'

RSpec.describe Conversations::Closure do
  let(:account) { create(:account, settings: { conversation_required_attributes: ['total'] }) }
  let(:conversation) { create(:conversation, account: account) }

  it 'leaves the conversation open and records a blocked transition without executing side effects' do
    expect { |block| expect(described_class.perform(conversation, &block)).to be false }.not_to yield_control
    expect(conversation.reload).to be_open
    expect(conversation.messages.where(private: true).last.content_attributes['closure_blocked']).to include('missing_attribute:total')
  end

  it 'executes side effects only when the closing transition is allowed' do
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

  it 'persists closure attributes together with the status using one validation' do
    conversation.update!(custom_attributes: { total: 20 })
    expect(Conversations::BusinessRulesGuard).to receive(:new).once.and_call_original

    described_class.perform(conversation, attributes: { additional_attributes: { closure_origin: 'followup' } })

    expect(conversation.saved_change_to_status).to eq(%w[open resolved])
    expect(conversation.reload.additional_attributes['closure_origin']).to eq('followup')
  end

  it 'uses the caller lock when the transition is already serialized' do
    conversation.update!(custom_attributes: { total: 20 })
    conversation.with_lock do
      expect(conversation).not_to receive(:with_lock)
      expect(described_class.perform(conversation, locked: true)).to be true
    end
    expect(conversation.reload).to be_resolved
  end

  it 'rolls back the close and its message if a later write fails under the caller lock' do
    conversation.update!(custom_attributes: { total: 20 })

    expect do
      conversation.with_lock(requires_new: true) do
        described_class.perform(conversation, locked: true) do
          create(:message, account: account, inbox: conversation.inbox, conversation: conversation, message_type: :outgoing)
          raise ActiveRecord::RecordInvalid, conversation.contact
        end
      end
    end.to raise_error(ActiveRecord::RecordInvalid)

    expect(conversation.reload).to be_open
    expect(conversation.messages.outgoing).to be_empty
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

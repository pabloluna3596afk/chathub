require 'rails_helper'

RSpec.describe Conversations::BulkUpdateService do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account, status: :open) }
  let(:params) { { ids: [conversation.display_id], fields: { status: 'resolved' } } }

  it 'updates an accessible conversation and returns its display ID' do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    results = described_class.new(account: account, user: agent, params: params).perform
    expect(results).to eq([{ id: conversation.display_id, status: 'updated' }])
    expect(conversation.reload).to be_resolved
  end

  it 'does not update a conversation outside the agent inboxes' do
    results = described_class.new(account: account, user: agent, params: params).perform
    expect(results).to eq([{ id: conversation.display_id, status: 'unavailable' }])
    expect(conversation.reload).to be_open
  end

  it 'does not update another account even for an administrator' do
    admin = create(:user, account: account, role: :administrator)
    other = create(:conversation, status: :open)
    result = described_class.new(account: account, user: admin, params: { ids: [other.display_id], fields: { status: 'resolved' } }).perform
    expect(result).to eq([{ id: other.display_id, status: 'unavailable' }])
    expect(other.reload).to be_open
  end

  it 'deduplicates IDs and preserves nil when removing an assignee' do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    conversation.update!(assignee: agent)
    result = described_class.new(account: account, user: agent,
                                 params: { ids: [conversation.display_id, conversation.display_id], fields: { assignee_id: nil } }).perform
    expect(result).to eq([{ id: conversation.display_id, status: 'updated' }])
    expect(conversation.reload.assignee_id).to be_nil
  end

  it 'reports a validation failure without applying labels from the same operation' do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    conversation.reload
    allow(conversation).to receive(:update!).and_raise(ActiveRecord::RecordInvalid.new(conversation))
    scope = instance_double(ActiveRecord::Relation)
    filter = instance_double(Conversations::PermissionFilterService, perform: scope)
    allow(Conversations::PermissionFilterService).to receive(:new).and_return(filter)
    allow(scope).to receive(:index_by).and_return({ conversation.display_id.to_s => conversation })
    result = described_class.new(account: account, user: agent, params: params.merge(labels: { add: ['priority'] })).perform
    expect(result).to eq([{ id: conversation.display_id, status: 'failed', errors: {} }])
    expect(conversation.reload.label_list).to be_empty
    expect(conversation).to be_open
  end

  it 'returns the missing attributes for a blocked close' do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    account.update!(settings: { conversation_required_attributes: ['total'] })

    result = described_class.new(account: account, user: agent, params: params).perform

    expect(result.first[:status]).to eq('failed')
    expect(result.first[:errors][:status]).to include(hash_including(attribute_key: 'total', code: 'required_on_resolve'))
    expect(conversation.reload).to be_open
    expect(conversation.messages.where(private: true).last.content_attributes['closure_blocked']).to be_present
  end
end

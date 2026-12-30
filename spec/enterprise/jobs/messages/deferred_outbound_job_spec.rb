require 'rails_helper'

RSpec.describe Messages::DeferredOutboundJob do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }
  let(:role) { create(:custom_role, account: account, permissions: ['conversation_manage']) }
  let(:payload) do
    described_class.new(conversation_id: conversation.id, user_id: user.id, content: 'Deferred reply').serialize
  end

  before do
    create(:inbox_member, user: user, inbox: conversation.inbox)
    account.account_users.find_by!(user: user).update!(custom_role: role)
  end

  it 'rechecks a custom role before sending a queued reply' do
    queued_payload = payload
    role.update!(permissions: ['conversation_participating_manage'])

    expect { described_class.execute(queued_payload) }.not_to change(Message, :count)
  end

  it 'allows a participant who retains access through a custom role' do
    queued_payload = payload
    role.update!(permissions: ['conversation_participating_manage'])
    create(:conversation_participant, account: account, conversation: conversation, user: user)

    described_class.execute(queued_payload)

    expect(conversation.messages.outgoing.sole.sender).to eq(user)
  end
end

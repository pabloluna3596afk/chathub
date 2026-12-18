require 'rails_helper'

RSpec.describe DataExports::Conversations::Selection do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }

  it 'keeps the custom-role conversation grant restricted to accessible inboxes' do
    role = create(:custom_role, account: account, permissions: ['conversation_manage'])
    agent.account_users.find_by!(account: account).update!(custom_role: role)
    inbox = create(:inbox, account: account)
    create(:inbox_member, user: agent, inbox: inbox)
    allowed = create(:conversation, account: account, inbox: inbox)
    create(:conversation, account: account)
    create(:conversation)
    expect(described_class.new(account: account, user: agent, filters: {}).scope).to contain_exactly(allowed)
  end
end

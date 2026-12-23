require 'rails_helper'

RSpec.describe Contacts::DuplicateCandidatesService do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:role) { create(:custom_role, account: account, permissions: ['conversation_participating_manage']) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Daniela Rivera') }
  let(:service) { described_class.new(account: account, user: agent, contact: contact) }

  before do
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    create(:inbox_member, inbox: inbox, user: agent)
  end

  it 'limits custom roles to identities from their permitted conversations' do
    visible = create(:contact, account: account, name: contact.name)
    hidden = create(:contact, account: account, name: contact.name)
    create(:contact, account: account, name: contact.name)
    create(:conversation, account: account, inbox: inbox, contact: visible, assignee: agent)
    create(:conversation, account: account, inbox: inbox, contact: hidden)

    expect(service.perform).to contain_exactly(visible)
  end

  it 'allows unlinked contacts when the custom role has contact_manage' do
    role.update!(permissions: ['contact_manage'])
    candidate = create(:contact, account: account, name: contact.name)

    expect(service.perform).to contain_exactly(candidate)
  end
end

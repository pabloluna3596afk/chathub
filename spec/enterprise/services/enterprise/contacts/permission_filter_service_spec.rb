require 'rails_helper'

RSpec.describe Contacts::PermissionFilterService, 'Enterprise contact visibility' do
  let(:account) { create(:account, settings: { agent_contact_visibility: 'all', agent_contact_export: true }) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:role) { create(:custom_role, account: account, permissions: permissions) }
  let(:membership) { account.account_users.find_by!(user: agent) }
  let(:contact) { create(:contact, account: account) }
  let(:service) { Contacts::PermissionFilterService.new(account.contacts, agent, account) }

  before { membership.update!(custom_role: role) }

  context 'without a contact permission' do
    let(:permissions) { ['conversation_manage'] }

    it 'ignores the more permissive basic agent settings' do
      expect(service.perform).not_to include(contact)
      expect(service.readable?).to be(false)
      expect(service.export?).to be(false)
    end

    it 'still allows the client inside an accessible conversation' do
      inbox = create(:inbox, account: account)
      create(:inbox_member, inbox: inbox, user: agent)
      conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
      context = { user: agent, account: account, account_user: membership }
      expect(ConversationPolicy.new(context, conversation).show?).to be(true)
      expect(ContactPolicy.new(context, contact).show?).to be(false)
    end
  end

  context 'with the saved legacy permission' do
    let(:permissions) { ['contact_manage'] }

    it 'preserves full visibility and import and export permissions' do
      account.update!(settings: { agent_contact_visibility: 'inbox', agent_contact_export: false })
      expect(service.perform).to include(contact)
      expect(service.export?).to be(true)
      policy = ContactPolicy.new({ user: agent, account: account, account_user: membership }, contact)
      expect(policy.import?).to be(true)
      expect(policy.destroy?).to be(false)
    end
  end

  context 'with full visibility' do
    let(:permissions) { ['contact_view_all'] }

    it 'requires its own download permission' do
      expect(service.perform).to include(contact)
      expect(service.export?).to be(false)
      role.update!(permissions: %w[contact_view_all contact_export])
      expect(Contacts::PermissionFilterService.new(account.contacts, agent, account).export?).to be(true)
    end
  end

  context 'with inbox visibility and downloads' do
    let(:permissions) { %w[contact_view_inbox contact_export] }

    it 'limits the role to its inboxes and assigned contacts' do
      expect(service.perform).not_to include(contact)
      contact.update!(assigned_agent: agent)
      expect(service.perform).to include(contact)
      expect(service.export?).to be(true)
    end

    it 'applies role revocation without a new login' do
      contact.update!(assigned_agent: agent)
      expect(service.perform).to include(contact)
      role.update!(permissions: [])
      access = Contacts::PermissionFilterService.new(account.contacts, agent, account)
      expect(access.perform).not_to include(contact)
      expect(access.export?).to be(false)
    end
  end

  context 'with download permission alone' do
    let(:permissions) { ['contact_export'] }

    it 'does not grant visibility or downloads' do
      expect(service.perform).to be_empty
      expect(service.export?).to be(false)
    end
  end
end

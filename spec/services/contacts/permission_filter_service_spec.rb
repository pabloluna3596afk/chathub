require 'rails_helper'

RSpec.describe Contacts::PermissionFilterService do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:service) { described_class.new(account.contacts, agent, account) }

  it 'preserves all contacts and disables downloads for an unconfigured agent' do
    expect(service.perform).to include(contact)
    expect(service.export?).to be(false)
  end

  it 'never includes another account even when passed an unscoped relation' do
    other = create(:contact)
    expect(described_class.new(Contact.all, admin, account).perform).to include(contact)
    expect(described_class.new(Contact.all, admin, account).perform).not_to include(other)
  end

  it 'keeps administrators unrestricted regardless of agent settings' do
    account.update!(settings: { agent_contact_visibility: 'inbox', agent_contact_export: false })
    access = described_class.new(account.contacts, admin, account)
    expect(access.perform).to include(contact)
    expect(access.export?).to be(true)
  end

  it 'denies users outside the account' do
    access = described_class.new(account.contacts, create(:user), account)
    expect(access.perform).to be_empty
    expect(access.readable?).to be(false)
    expect(access.export?).to be(false)
  end

  it 'preserves bot and internal scopes' do
    bot = create(:agent_bot)
    expect(described_class.new(account.contacts, bot, account).perform).to include(contact)
    expect(described_class.new(account.contacts, nil, account).perform).to include(contact)
  end

  context 'with inbox visibility' do
    before { account.update!(settings: { agent_contact_visibility: 'inbox', agent_contact_export: true }) }

    it 'hides unlinked contacts from an agent with no inboxes' do
      expect(service.perform).not_to include(contact)
      expect(service.export?).to be(true)
    end

    it 'includes assigned contacts even without an inbox or the owner feature' do
      contact.update!(assigned_agent: agent)
      expect(service.perform).to include(contact)
    end

    it 'includes a contact with a channel in a member inbox before any conversation exists' do
      create(:inbox_member, inbox: inbox, user: agent)
      create(:contact_inbox, contact: contact, inbox: inbox)
      expect(service.perform).to include(contact)
    end

    it 'includes a contact with a conversation in a member inbox' do
      create(:inbox_member, inbox: inbox, user: agent)
      create(:conversation, account: account, inbox: inbox, contact: contact)
      expect(service.perform).to include(contact)
    end

    it 'does not duplicate a contact linked to several member inboxes' do
      [inbox, create(:inbox, account: account)].each do |item|
        create(:inbox_member, inbox: item, user: agent)
        create(:contact_inbox, contact: contact, inbox: item)
      end
      expect(service.perform.where(id: contact.id).count).to eq(1)
    end

    it 'honors a removed inbox membership on the next evaluation' do
      membership = create(:inbox_member, inbox: inbox, user: agent)
      create(:contact_inbox, contact: contact, inbox: inbox)
      expect(service.perform).to include(contact)
      membership.destroy!
      expect(service.perform).not_to include(contact)
    end

    it 'honors release of an assigned contact' do
      contact.update!(assigned_agent: agent)
      expect(service.perform).to include(contact)
      contact.update!(assigned_agent: nil)
      expect(service.perform).not_to include(contact)
    end
  end
end

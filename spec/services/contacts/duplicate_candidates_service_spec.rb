require 'rails_helper'

RSpec.describe Contacts::DuplicateCandidatesService do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'María Torres', document_number: 'AB-123') }
  let(:service) { described_class.new(account: account, user: admin, contact: contact) }

  it 'matches a full name without case or outer whitespace and excludes other accounts and itself' do
    candidate = create(:contact, account: account, name: 'maría torres ')
    create(:contact, name: 'María Torres')
    create(:contact, account: account, name: 'María')

    expect(service.perform).to contain_exactly(candidate)
  end

  it 'matches a document independently of the name' do
    candidate = create(:contact, account: account, name: 'M. Torres', document_number: 'ab-123')

    expect(service.perform).to contain_exactly(candidate)
  end

  it 'matches phone and email independently without returning the same contact twice' do
    contact.update!(phone_number: '+593991234567', email: 'maria@local.test')
    phone_match = build(:contact, account: account, name: 'María Torres', phone_number: '+593991234567')
    phone_match.save!(validate: false) # Reproduce a legacy import before the uniqueness validation.
    email_match = build(:contact, account: account, email: 'MARIA@local.test')
    email_match.save!(validate: false)

    expect(service.perform).to contain_exactly(phone_match, email_match)
  end

  it 'does not suggest blank identities or a single given name' do
    contact.update!(name: 'María', document_number: nil)
    create(:contact, account: account, name: 'María')

    expect(service.perform).to be_empty
  end

  context 'with an agent' do
    let(:agent) { create(:user, account: account, role: :agent) }
    let(:inbox) { create(:inbox, account: account) }
    let(:service) { described_class.new(account: account, user: agent, contact: contact) }

    it 'excludes contacts with only inaccessible conversations and permits visible contacts' do
      visible = create(:contact, account: account, name: contact.name)
      hidden = create(:contact, account: account, name: contact.name)
      create(:inbox_member, inbox: inbox, user: agent)
      create(:conversation, account: account, inbox: inbox, contact: visible)
      create(:conversation, account: account, contact: hidden)

      expect(service.perform).to contain_exactly(visible)
      expect(service.mergeable?(visible)).to be(true)
      expect(service.mergeable?(hidden)).to be(false)
    end

    it 'does not allow merging a contact with both visible and inaccessible conversations' do
      create(:inbox_member, inbox: inbox, user: agent)
      create(:conversation, account: account, inbox: inbox, contact: contact)
      create(:conversation, account: account, contact: contact)

      expect(service.visible_contacts).to include(contact)
      expect(service.mergeable?(contact)).to be(false)
    end
  end
end

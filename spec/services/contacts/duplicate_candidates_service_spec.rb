require 'rails_helper'

RSpec.describe Contacts::DuplicateCandidatesService do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'María Torres', document_number: 'AB-123') }
  let(:service) { described_class.new(account: account, user: admin, contact: contact) }

  it 'keeps unlinked candidates when a conversation has no contact', :pr_regression do
    candidate = create(:contact, account: account, name: contact.name)
    orphan = create(:conversation, account: account)
    orphan.update_column(:contact_id, nil) # rubocop:disable Rails/SkipsModelValidations -- Legacy contactless row.

    expect(service.perform).to contain_exactly(candidate)
  end

  it 'limits candidates to the first twenty identities' do
    candidates = create_list(:contact, 21, account: account, name: contact.name)

    expect(service.perform).to eq(candidates.first(20))
  end

  it 'uses the conversation scope for an agent bot without an account membership' do
    bot = create(:agent_bot)
    candidate = create(:contact, account: account, name: contact.name)
    create(:conversation, account: account, contact: candidate)
    bot_service = described_class.new(account: account, user: bot, contact: contact)

    expect(bot_service.perform).to contain_exactly(candidate)
    expect(bot_service.mergeable?(candidate)).to be(true)
  end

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

    it 'ignores contactless hidden conversations when checking merge eligibility', :pr_regression do
      candidate = create(:contact, account: account, name: contact.name)
      create(:inbox_member, inbox: inbox, user: agent)
      create(:conversation, account: account, inbox: inbox, contact: candidate)
      orphan = create(:conversation, account: account)
      orphan.update_column(:contact_id, nil) # rubocop:disable Rails/SkipsModelValidations -- Legacy contactless row.

      expect(service.mergeable?(candidate)).to be(true)
    end

    it 'uses the same inbox or team access as ConversationPolicy without crossing accounts' do
      team = create(:team, account: account)
      create(:team_member, team: team, user: agent)
      create(:inbox_member, inbox: inbox, user: agent)
      inbox_contact = create(:contact, account: account, name: contact.name)
      team_contact = create(:contact, account: account, name: contact.name)
      hidden = create(:contact, account: account, name: contact.name)
      inbox_conversation = create(:conversation, account: account, inbox: inbox, contact: inbox_contact)
      team_conversation = create(:conversation, account: account, team: team, contact: team_contact)
      hidden_conversation = create(:conversation, account: account, team: create(:team, account: account), contact: hidden)
      other_account = create(:account)
      other_team = create(:team, account: other_account)
      create(:team_member, team: other_team, user: agent)
      other_contact = create(:contact, account: other_account, name: contact.name)
      create(:conversation, account: other_account, team: other_team, contact: other_contact)
      context = { account: account, user: agent, account_user: account.account_users.find_by!(user: agent) }

      expect(ConversationPolicy.new(context, inbox_conversation).show?).to be(true)
      expect(ConversationPolicy.new(context, team_conversation).show?).to be(true)
      expect(ConversationPolicy.new(context, hidden_conversation).show?).to be(false)
      expect(service.perform).to contain_exactly(inbox_contact, team_contact, hidden)
      expect(service.mergeable?(team_contact)).to be(true)
      expect(service.mergeable?(hidden)).to be(false)
    end

    it 'rejects merging a team-visible contact that also has an inaccessible conversation' do
      team = create(:team, account: account)
      create(:team_member, team: team, user: agent)
      create(:conversation, account: account, contact: contact, team: team)
      create(:conversation, account: account, contact: contact)

      expect(service.visible_contacts).to include(contact)
      expect(service.mergeable?(contact)).to be(false)
    end

    it 'keeps all contacts visible by default but denies merging inaccessible conversations' do
      visible = create(:contact, account: account, name: contact.name)
      hidden = create(:contact, account: account, name: contact.name)
      create(:inbox_member, inbox: inbox, user: agent)
      create(:conversation, account: account, inbox: inbox, contact: visible)
      create(:conversation, account: account, contact: hidden)

      expect(service.perform).to contain_exactly(visible, hidden)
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

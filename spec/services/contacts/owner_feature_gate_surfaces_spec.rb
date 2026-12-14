require 'rails_helper'

RSpec.describe Contacts::OwnerFeatureGate do
  let(:plan) { Plan.create!(name: 'Negocio', slug: 'negocio', feature_keys: %w[contact_owner customer_data_export]) }
  let(:account) { create(:account, plan: plan) }
  let(:owner) { create(:user, account: account, role: :administrator, name: 'Owner') }
  let(:contact) { create(:contact, :with_email, account: account, assigned_agent: owner) }

  it 'keeps the push/webhook data and Liquid variable when disabled' do
    account.update!(settings: { contact_owner_enabled: false })
    expect(contact.push_event_data).to include(assigned_agent_id: owner.id)
    expect(contact.webhook_data).to include(assigned_agent_id: owner.id)
    expect(ContactDrop.new(contact).assigned_agent.name).to eq('Owner')
  end

  it 'rejects an export after its queued account is downgraded' do
    arguments = [account.id, owner.id, %w[name assigned_agent], {}]
    account.update!(plan: Plan.create!(name: 'Inicio', slug: 'inicio', feature_keys: ['customer_data_export']))
    expect { Account::ContactsExportJob.perform_now(*arguments) }.to raise_error(CustomExceptions::ContactOwner)
    expect(account.reload.contacts_export).not_to be_attached
  end

  it 'rejects a queued saved owner filter when the master was disabled' do
    account.update!(settings: { contact_owner_enabled: false })
    payload = [{ attribute_key: 'assigned_agent_id', filter_operator: 'equal_to', values: [owner.id] }]
    expect do
      Account::ContactsExportJob.perform_now(account.id, owner.id, ['name'], { payload: payload })
    end.to raise_error(CustomExceptions::ContactOwner)
    expect(account.reload.contacts_export).not_to be_attached
  end

  it 'filters and exports owners while enabled' do
    contact
    payload = [{ attribute_key: 'assigned_agent_id', filter_operator: 'equal_to', values: [owner.id], query_operator: nil }]
    result = Contacts::FilterService.new(account, owner, { payload: payload }.with_indifferent_access).perform
    expect(result[:contacts]).to contain_exactly(contact)
    Account::ContactsExportJob.perform_now(account.id, owner.id, %w[name assigned_agent], {})
    expect(account.reload.contacts_export.download).to include(owner.available_name)
  end

  it 'removes owner columns and aggregations from saved contact reports while keeping conversation assignees' do
    inbox = create(:inbox, account: account)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact, assignee: owner)
    panel = build(:saved_report_panel, account: account, created_by: owner)
    runner = Reports::PanelRunnerService.new(panel: panel, account: account, user: owner)
    widget = { id: 'contacts', type: 'table', table_kind: 'contacts', columns: %w[name assignee],
               column_aggregations: { assignee: 'count' } }.with_indifferent_access
    account.update!(settings: { contact_owner_enabled: false })
    result = runner.send(:build_detail_table_widget, widget, 1.hour.ago, 1.hour.from_now)
    expect(result[:columns]).to eq(['name'])
    expect(result[:rows].first).not_to have_key(:assignee)
    expect(result[:totals][:columns]).not_to have_key('assignee')
    expect(runner.send(:filtered_conversation_rows, 1.hour.ago, 1.hour.from_now).first[:assignee]).to eq(owner.available_name)
    expect(conversation.reload.assignee).to eq(owner)
  end
end

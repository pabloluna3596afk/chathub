require 'rails_helper'

RSpec.describe Contacts::PermissionFilterService do
  let(:account) { create(:account, settings: { agent_contact_visibility: 'inbox', agent_contact_export: true }) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let!(:visible) { create(:contact, account: account, email: 'visible@local.test', assigned_agent: agent) }
  let!(:hidden) { create(:contact, account: account, email: 'hidden@local.test') }

  it 'filters explicit and select-all bulk selections with the same rule' do
    explicit = Contacts::BulkSelectionResolver.new(account: account, user: agent, params: { ids: [visible.id, hidden.id] })
    all = Contacts::BulkSelectionResolver.new(account: account, user: agent, params: { select_all: true })
    expect(explicit.contact_ids).to eq([visible.id])
    expect(all.contact_ids).to eq([visible.id])
  end

  it 'does not include hidden contacts in a download or its signature' do
    selection = DataExports::ContactSelection.new(account: account, user: agent, options: {})
    expect(selection.contacts).to contain_exactly(visible)
    previous = selection.visibility_signature
    hidden.update!(assigned_agent: agent)
    expect(selection.visibility_signature).not_to eq(previous)
  end

  it 'revokes a saved download when the member loses a previously exported contact' do
    account.enable_features!('customer_data_export')
    selection = DataExports::ContactSelection.new(account: account, user: agent, options: {})
    export = account.data_exports.create!(name: 'Contacts', initiated_by: agent,
                                          export_options: { column_names: ['name'], contact_visibility_signature: selection.visibility_signature })
    expect(export.requester_authorized?).to be(true)
    visible.update!(assigned_agent: nil)
    expect(export.requester_authorized?).to be(false)
  end

  it 'requires the existing download entitlement even when the administrator grants export' do
    account.disable_features!('customer_data_export')
    membership = account.account_users.find_by!(user: agent)
    context = { user: agent, account: account, account_user: membership }
    expect(ContactPolicy.new(context, Contact).export?).to be(true)
    expect(DataExportPolicy.new(context, DataExport).create?).to be(false)
  end

  it 'does not invalidate a saved selection when a new contact arrives after its upper bound' do
    account.enable_features!('customer_data_export')
    selection = DataExports::ContactSelection.new(account: account, user: agent, options: {})
    export = account.data_exports.create!(name: 'Contacts', initiated_by: agent,
                                          export_options: { column_names: ['name'], contact_selection_max_id: visible.id,
                                                            contact_visibility_signature: selection.visibility_signature(upper_id: visible.id) })
    create(:contact, account: account, assigned_agent: agent, email: 'new@local.test')
    expect(export.requester_authorized?).to be(true)
    expect(DataExports::ContactSelection.for_export(export).contacts).to contain_exactly(visible)
  end

  it 'does not broadcast identity updates to hidden-contact agents' do
    admin = create(:user, account: account, role: :administrator)
    expect(Contacts::AudienceService.tokens(hidden)).to contain_exactly(admin.pubsub_token)
    expect(Contacts::AudienceService.tokens(visible)).to contain_exactly(admin.pubsub_token, agent.pubsub_token)
  end

  it 'rechecks permissions when a queued contact broadcast runs' do
    account.update!(settings: { agent_contact_visibility: 'all' })
    account.update!(settings: { agent_contact_visibility: 'inbox' })
    allow(ActionCableBroadcastJob).to receive(:perform_now)
    Contacts::BroadcastJob.perform_now(Events::Types::CONTACT_UPDATED, account.id, hidden.id)
    expect(ActionCableBroadcastJob).to have_received(:perform_now).with([], Events::Types::CONTACT_UPDATED, anything)
  end

  it 'hides sales without an accessible conversation when their contact is hidden' do
    stage = create(:pipeline_stage, account: account)
    sale = create(:opportunity, account: account, contact: hidden, pipeline_stage: stage)
    scope = Opportunities::PermissionFilterService.new(account.opportunities, agent, account).perform
    expect(scope).not_to include(sale)
    hidden.update!(assigned_agent: agent)
    expect(scope.reload).to include(sale)
  end

  it 'hides the identity of an appointment without an accessible contact or conversation' do
    connection = create(:calendar_connection, account: account)
    connection.connection_calendars.create!(account: account, external_id: 'primary', is_enabled: true)
    record = build(:calendar_event, account: account, calendar_connection: connection, external_calendar_id: 'primary',
                                    contact: hidden, conversation: nil)
    visibility = Calendar::EventVisibility.new(account: account, user: agent)
    payload = { id: 'event', summary: 'Private appointment', contact: { name: hidden.name }, start: 'start', end: 'end' }
    expect(visibility.call(payload, record)).to eq(id: 'event', summary: I18n.t('integration_apps.calendars.busy'), start: 'start', end: 'end')
    hidden.update!(assigned_agent: agent)
    expect(visibility.call(payload, record)).to eq(payload.merge(read_only: false))
  end

  it 'allows asynchronous contact destruction after its account has been removed' do
    account.destroy!
    expect { Contact.find(visible.id).destroy! }.to change(Contact, :count).by(-1)
  end

  it 'denies a queued deletion after its requester is removed from the account' do
    account.account_users.find_by!(user: agent).destroy!
    operation = Contacts::BulkActionService.new(account: account, user: agent, params: { ids: [visible.id], action_name: 'delete' })
    expect { operation.perform }.to raise_error(Pundit::NotAuthorizedError)
    expect(Contact.exists?(visible.id)).to be(true)
  end
end

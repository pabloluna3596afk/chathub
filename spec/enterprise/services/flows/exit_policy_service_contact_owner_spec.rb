require 'rails_helper'

RSpec.describe Flows::ExitPolicyService, :real_redis do
  let(:plan) { Plan.create!(name: 'Owner flows', slug: SecureRandom.hex(8), feature_keys: ['contact_owner']) }
  let(:account) { create(:account, plan: plan, settings: { contact_owner_offline_policy: 'always' }) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let(:owner) { create(:user, account: account) }
  let(:contact) { create(:contact, account: account, assigned_agent_id: owner.id) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, status: :pending) }
  let(:flow) do
    Flow.create!(account: account, name: 'Owner exit', exit_policy: {
                   on_handoff: { status: 'open', assignee_mode: 'contact_owner', private_note: false }
                 })
  end
  let(:run) { FlowRun.create!(account: account, conversation: conversation, flow: flow) }

  before do
    account.enable_features!('contact_owner')
    create(:inbox_member, inbox: inbox, user: owner)
  end

  it 'uses the shared resolver when the Flow hands off to humans' do
    described_class.new(run: run, event: :on_handoff).perform
    expect(conversation.reload).to have_attributes(assignee: owner, status: 'open', ai_assignee: nil)
  end

  it 'preserves a saved owner policy while master off exits normally without reading the contact owner' do
    account.update!(settings: { contact_owner_enabled: false })
    expect(ContactOwners::Resolver).not_to receive(:new)
    described_class.new(run: run, event: :on_handoff).perform
    expect(conversation.reload).to have_attributes(assignee: nil, status: 'open')
    expect(flow.reload.exit_policy.dig('on_handoff', 'assignee_mode')).to eq('contact_owner')
  end

  it 'reserves only once through the Flow and generic bot handoff paths' do
    account.update!(settings: { contact_owner_offline_policy: 'reserve' })
    described_class.new(run: run, event: :on_handoff).perform
    expect(conversation.reload.contact_owner_routing.state).to eq('reserved')
    expect(enqueued_jobs.count { |job| job[:job] == ContactOwners::ReservationJob }).to eq(1)
  end

  it 'respects a target team even when the owner belongs to the inbox' do
    team = create(:team, account: account, allow_auto_assign: false)
    flow.update!(exit_policy: { on_handoff: { status: 'open', assignee_mode: 'team', team_id: team.id, private_note: false } })
    described_class.new(run: run, event: :on_handoff).perform
    expect(conversation.reload).to have_attributes(assignee: nil, team: team)
  end

  it 'gives the owner priority over Captain last-agent routing at human handoff' do
    other = create(:user, account: account)
    create(:inbox_member, inbox: inbox, user: other)
    assistant = create(:captain_assistant, account: account)
    conversation.update!(ai_assignee: assistant, status: :pending)
    routing = Captain::HandoffRouter::Routing.new(assignee: other, conversation: conversation)
    conversation.bot_handoff!(routing: routing)
    expect(conversation.reload).to have_attributes(assignee: owner, ai_assignee: nil, status: 'open')
  end
end

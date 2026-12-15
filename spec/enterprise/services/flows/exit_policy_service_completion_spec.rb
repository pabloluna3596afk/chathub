require 'rails_helper'

RSpec.describe Flows::ExitPolicyService, :real_redis do
  let(:plan) { Plan.create!(name: 'Flow completion', slug: SecureRandom.hex(8), feature_keys: ['contact_owner']) }
  let(:account) { create(:account, plan: plan) }
  let(:auto_assignment) { false }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: auto_assignment) }
  let(:owner) { create(:user, account: account) }
  let(:other) { create(:user, account: account) }
  let(:contact) { create(:contact, account: account, assigned_agent_id: owner.id) }
  let(:initial_status) { :pending }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, status: initial_status) }
  let(:team) { create(:team, account: account, allow_auto_assign: true) }
  let(:owner_on_team) { true }
  let(:mode) { 'keep' }
  let(:flow) do
    Flow.create!(account: account, name: 'Complete into human queue', exit_policy: {
                   on_complete: { status: 'open', assignee_mode: mode, agent_id: other.id, team_id: team.id, private_note: false }
                 })
  end
  let(:run) { FlowRun.create!(account: account, conversation: conversation, flow: flow) }

  before do
    account.enable_features!('contact_owner')
    account.disable_features!('assignment_v2')
    [owner, other].each do |user|
      create(:inbox_member, inbox: inbox, user: user)
      OnlineStatusTracker.update_presence(account.id, 'User', user.id)
      OnlineStatusTracker.set_status(account.id, user.id, 'online')
    end
    create(:team_member, team: team, user: other)
    create(:team_member, team: team, user: owner) if owner_on_team
  end

  exit_modes = %w[keep agent team]
  [false, true].each do |automatic|
    context "with inbox automatic assignment #{automatic}" do
      let(:auto_assignment) { automatic }

      exit_modes.each do |exit_mode|
        context "with open/#{exit_mode}" do
          let(:mode) { exit_mode }

          it 'gives the online owner priority when completion opens human attention' do
            run
            expect(conversation).to be_in_flow
            expect(conversation.reload.assignee).to be_nil
            described_class.new(run: run, event: :on_complete).perform
            expect(conversation.reload).to have_attributes(status: 'open', assignee: owner, ai_assignee: nil)
            expect(conversation.team).to eq(team) if mode == 'team'
            expect(run.reload).to be_completed
          end
        end
      end

      context 'when the owner is outside the explicit destination team' do
        let(:mode) { 'team' }
        let(:owner_on_team) { false }

        it 'preserves team access and assigns its eligible member instead of the owner' do
          described_class.new(run: run, event: :on_complete).perform
          expect(conversation.reload).to have_attributes(status: 'open', assignee: other, team: team)
          expect(conversation.contact_owner_reservation).to be_nil
        end
      end
    end
  end

  exit_modes.each do |exit_mode|
    context "when an already open Flow completes with #{exit_mode}" do
      let(:mode) { exit_mode }
      let(:initial_status) { :open }
      let(:auto_assignment) { true }

      it 'resolves the owner after Flow control ends and before fallback assignment' do
        run
        expect(conversation).to be_in_flow
        expect(conversation.reload.assignee).to be_nil
        described_class.new(run: run, event: :on_complete).perform
        expect(conversation.reload).to have_attributes(status: 'open', assignee: owner)
        expect(conversation.team).to eq(team) if mode == 'team'
      end
    end

    context "when completion reserves through open/#{exit_mode}" do
      let(:mode) { exit_mode }
      let(:auto_assignment) { true }

      it 'keeps a single reservation ahead of V1 and the Flow fallback' do
        account.update!(settings: { contact_owner_offline_policy: 'reserve' })
        OnlineStatusTracker.set_status(account.id, owner.id, 'offline')
        described_class.new(run: run, event: :on_complete).perform
        expect(conversation.reload).to have_attributes(status: 'open', assignee: nil)
        expect(conversation.contact_owner_routing).to have_attributes(state: 'reserved', owner_id: owner.id)
        expect(conversation.team).to eq(team) if mode == 'team'
        expect(enqueued_jobs.count { |job| job[:job] == ContactOwners::ReservationJob }).to eq(1)
      end
    end
  end

  it 'retains bot and Flow control until completion hands over to the owner' do
    run
    bot = create(:agent_bot, account: account)
    conversation.update!(ai_assignee: bot)
    ContactOwners::RoutingService.new(conversation).incoming
    expect(conversation.reload).to have_attributes(status: 'pending', ai_assignee: bot, assignee: nil)
    described_class.new(run: run, event: :on_complete).perform
    expect(conversation.reload).to have_attributes(status: 'open', ai_assignee: nil, assignee: owner)
  end

  context 'when Captain returns to the inbox and the Flow specifies a team' do
    let(:mode) { 'team' }
    let(:owner_on_team) { false }

    it 'checks the owner against the explicit Flow team rather than an empty Captain routing plan' do
      run
      account.enable_features!('captain_integration')
      assistant = account.captain_assistants.customer_visible.sole
      create(:captain_inbox, inbox: inbox, captain_assistant: assistant)
      conversation.update!(ai_assignee: assistant, status: :pending)
      flow.update!(exit_policy: { on_handoff: flow.exit_policy.fetch('on_complete') })
      described_class.new(run: run, event: :on_handoff).perform
      expect(conversation.reload).to have_attributes(status: 'open', assignee: other, team: team, ai_assignee: nil)
    end
  end

  %w[on_complete on_human_break].each do |event|
    it "preserves a manual human takeover during #{event}" do
      run
      request_conversation = account.conversations.find(conversation.id)
      Conversations::AssignmentService.new(conversation: request_conversation, assignee_id: other.id).perform
      flow.update!(exit_policy: { event => { status: 'open', assignee_mode: 'agent', agent_id: owner.id, private_note: false } })
      described_class.new(run: run, event: event, agent_user: other).perform
      expect(conversation.reload).to have_attributes(status: 'open', assignee: other)
      expect(conversation.contact_owner_reservation).to be_nil
    end
  end
end

require 'rails_helper'

RSpec.describe ConversationPolicy::Scope do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:team) { create(:team, account: account) }
  let(:role) { create(:custom_role, account: account, permissions: permissions) }
  let(:membership) { account.account_users.find_by!(user: agent) }
  let(:context) { { user: agent, account: account, account_user: membership } }
  let(:permissions) { [] }

  before do
    membership.update!(custom_role: role)
    create(:team_member, team: team, user: agent)
  end

  [
    [],
    ['conversation_manage'],
    ['conversation_unassigned_manage'],
    ['conversation_participating_manage'],
    %w[conversation_unassigned_manage conversation_participating_manage]
  ].each do |role_permissions|
    context "with #{role_permissions.join(', ')} permissions" do
      let(:permissions) { role_permissions }

      it 'matches show? for team-only access, assignments, participants and bot assignments' do
        own = create(:conversation, account: account, team: team, assignee: agent)
        unassigned = create(:conversation, account: account, team: team)
        other = create(:conversation, account: account, team: team, assignee: create(:user, account: account))
        participating = create(:conversation, account: account, team: team, assignee: create(:user, account: account))
        create(:inbox_member, inbox: participating.inbox, user: agent)
        create(:conversation_participant, account: account, conversation: participating, user: agent)
        bot = create(:conversation, account: account, team: team, ai_assignee: create(:agent_bot, account: account))
        hidden = create(:conversation, account: account, team: create(:team, account: account))
        foreign = create(:conversation)
        records = [own, unassigned, other, participating, bot, hidden, foreign]
        expected = records.select { |record| ConversationPolicy.new(context, record).show? }

        expect(described_class.new(context, Conversation.all).resolve).to match_array(expected)
      end
    end
  end
end

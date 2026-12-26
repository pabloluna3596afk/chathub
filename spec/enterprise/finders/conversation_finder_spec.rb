require 'rails_helper'

RSpec.describe ConversationFinder do
  describe '#perform_meta_only' do
    let(:account) { create(:account) }
    let(:agent) { create(:user, account: account, role: :agent) }
    let(:other_agent) { create(:user, account: account, role: :agent) }
    let(:inbox) { create(:inbox, account: account) }

    before do
      Current.account = account
      create(:inbox_member, user: agent, inbox: inbox)
      account.account_users.find_by(user: agent).update!(
        role: :agent,
        custom_role: create(:custom_role, account: account, permissions: %w[conversation_participating_manage])
      )
    end

    it 'counts participant-filtered conversations once when assigned conversations have multiple participants' do
      assigned_conversation = create(:conversation, account: account, inbox: inbox, assignee: agent)
      participating_conversation = create(:conversation, account: account, inbox: inbox, assignee: other_agent)
      create(:conversation, account: account, inbox: inbox, assignee: other_agent)

      2.times do
        participant = create(:user, account: account, role: :agent)
        create(:inbox_member, user: participant, inbox: inbox)
        create(:conversation_participant, account: account, conversation: assigned_conversation, user: participant)
      end
      create(:conversation_participant, account: account, conversation: participating_conversation, user: agent)

      result = described_class.new(agent, { status: 'open' }).perform_meta_only

      expect(result[:count]).to eq({
                                     mine_count: 1,
                                     assigned_count: 2,
                                     unassigned_count: 0,
                                     all_count: 2,
                                     ai_count: 0,
                                     captain_waiting_count: 0
                                   })
    end
  end

  describe 'Captain views' do
    # Captain starts every new conversation of its inboxes as pending and owns it, whatever status is asked for, so the
    # status and the owner the scenario needs are set afterwards.
    def create_conversation(status:, ai_assignee: nil, **attributes)
      create(:conversation, status: status, **attributes).tap do |conversation|
        conversation.update_columns( # rubocop:disable Rails/SkipsModelValidations
          status: Conversation.statuses.fetch(status.to_s),
          ai_assignee_type: ai_assignee&.class&.name,
          assignee_agent_bot_id: ai_assignee&.id
        )
        conversation.reload
      end
    end
    let(:account) { create(:account) }
    let(:admin) { create(:user, account: account, role: :administrator) }
    let(:other_agent) { create(:user, account: account, role: :agent) }
    let(:captain_inbox) { create(:inbox, account: account) }
    let(:plain_inbox) { create(:inbox, account: account) }
    let(:assistant) { create(:captain_assistant, account: account) }
    let(:agent_bot) { create(:agent_bot, account: account) }
    before do
      Current.account = account
      create(:captain_inbox, inbox: captain_inbox, captain_assistant: assistant)
    end

    let!(:ai_conversation) { create_conversation(account: account, inbox: captain_inbox, status: :pending, ai_assignee: assistant) }
    let!(:ai_with_owner) { create_conversation(account: account, inbox: captain_inbox, status: :pending, assignee: other_agent) }
    let!(:escalated) do
      create_conversation(account: account, inbox: captain_inbox, status: :pending, ai_assignee: assistant).tap(&:bot_handoff!)
    end
    let!(:open_unassigned) { create_conversation(account: account, inbox: plain_inbox, status: :open) }
    let!(:mine) { create_conversation(account: account, inbox: captain_inbox, status: :open, assignee: admin) }
    let!(:others) { create_conversation(account: account, inbox: plain_inbox, status: :open, assignee: other_agent) }
    let!(:bot_owned) { create_conversation(account: account, inbox: captain_inbox, status: :pending, ai_assignee: agent_bot) }
    let!(:resolved_one) { create_conversation(account: account, inbox: captain_inbox, status: :resolved) }

    def ids(result)
      result[:conversations].map(&:id)
    end

    # develop's fast unassigned_count leaves AgentBot-owned rows out while the list keeps them; the tab rows minus those rows must match it.
    let(:unassigned_rows_without_bots) { ->(result) { result[:conversations].count { |c| c.assignee_agent_bot_id.nil? } } }

    # rubocop:disable RSpec/MultipleMemoizedHelpers
    describe 'the Captain view' do
      def reply(conversation, sender: assistant, **attributes)
        create(:message, { account: conversation.account, inbox: conversation.inbox, conversation: conversation,
                           message_type: :outgoing, sender: sender }.merge(attributes))
      end

      def view(user = admin, **params)
        described_class.new(user, { conversation_type: 'captain' }.merge(params)).perform
      end

      let!(:resolved_by_captain) { create_conversation(account: account, inbox: captain_inbox, status: :resolved) }
      let!(:taken) { create_conversation(account: account, inbox: captain_inbox, status: :open, assignee: admin) }
      let!(:snoozed) { create_conversation(account: account, inbox: plain_inbox, status: :snoozed, assignee: other_agent) }

      before { [resolved_by_captain, taken, taken, snoozed].each { |conversation| reply(conversation) } }

      it 'opens on every conversation Captain took part in, once each and whatever their status' do
        expected = [ai_conversation, escalated, resolved_by_captain, taken, snoozed].map(&:id)

        expect(ids(view)).to match_array(expected)
        expect(ids(view(status: 'all'))).to match_array(expected)
        expect(view[:count]).to include(all_count: 5, mine_count: 1, unassigned_count: 2, ai_count: 1)
      end

      it 'narrows the list with the status filter, reading what Captain attends as open' do
        expect(ids(view(status: 'open'))).to contain_exactly(ai_conversation.id, escalated.id, taken.id)
        expect(ids(view(status: 'resolved'))).to contain_exactly(resolved_by_captain.id)
        expect(ids(view(status: 'snoozed'))).to contain_exactly(snoozed.id)
        expect(ids(view(status: 'pending'))).to be_empty
      end

      it 'narrows the list with the assignee tabs' do
        expect(ids(view(assignee_type: 'me'))).to contain_exactly(taken.id)
        expect(ids(view(assignee_type: 'unassigned'))).to contain_exactly(escalated.id, resolved_by_captain.id)
      end

      it 'does not count private notes, customer messages, people or other bots' do
        reply(others, private: true)
        reply(open_unassigned, sender: open_unassigned.contact, message_type: :incoming)
        reply(mine, sender: admin)
        reply(bot_owned, sender: agent_bot)

        expect(ids(view)).not_to include(others.id, open_unassigned.id, mine.id, bot_owned.id)
      end

      it 'keeps a conversation Captain handed off without writing after a person takes it' do
        create(:conversation_outcome, account: account, assistant: assistant, conversation: mine, inbox: captain_inbox, handoff_at: Time.current)
        create(:conversation_outcome, account: account, assistant: assistant, conversation: others, inbox: plain_inbox)

        expect(ids(view)).to include(mine.id)
        expect(ids(view)).not_to include(others.id)
      end

      it 'leaves out other accounts' do
        foreign = create(:conversation)
        reply(foreign, sender: create(:captain_assistant, account: foreign.account))

        expect(ids(view)).not_to include(foreign.id)
      end

      it 'shows an agent only the inboxes they belong to' do
        create(:inbox_member, user: other_agent, inbox: plain_inbox)

        expect(ids(view(other_agent))).to contain_exactly(snoozed.id)
        expect(view(other_agent)[:count]).to include(all_count: 1, ai_count: 0)
      end

      it 'respects a custom role limited to unassigned conversations and its own' do
        create(:inbox_member, user: other_agent, inbox: captain_inbox)
        role = create(:custom_role, account: account, permissions: ['conversation_unassigned_manage'])
        account.account_users.find_by(user: other_agent).update!(custom_role: role)

        expect(ids(view(other_agent))).to contain_exactly(escalated.id, resolved_by_captain.id)
      end

      it 'keeps the sort order and the pages' do
        [ai_conversation, escalated, resolved_by_captain, taken, snoozed].each_with_index do |conversation, index|
          conversation.update_columns(last_activity_at: index.hours.ago) # rubocop:disable Rails/SkipsModelValidations
        end

        with_modified_env CONVERSATION_RESULTS_PER_PAGE: '3' do
          expect(ids(view)).to eq([ai_conversation.id, escalated.id, resolved_by_captain.id])
          expect(ids(view(page: 2))).to eq([taken.id, snoozed.id])
        end
      end

      describe 'the tabs' do
        let!(:resolved_by_person) { create_conversation(account: account, inbox: captain_inbox, status: :resolved) }

        before do
          reply(resolved_by_person)
          reply(resolved_by_person, sender: other_agent)
        end

        it 'lists in Now what Captain attends, whatever the status filter says' do
          expect(ids(view(captain_tab: 'now'))).to contain_exactly(ai_conversation.id)
          expect(ids(view(captain_tab: 'now', status: 'resolved'))).to contain_exactly(ai_conversation.id)
        end

        it 'lists in Passed what Captain handed to a person, the ones nobody has taken first' do
          result = view(captain_tab: 'passed', status: 'resolved')

          expect(ids(result)).to contain_exactly(escalated.id, taken.id, snoozed.id)
          expect(ids(result).first).to eq(escalated.id)
        end

        it 'lists in Resolved only what closed with no person involved' do
          expect(ids(view(captain_tab: 'resolved', status: 'open'))).to contain_exactly(resolved_by_captain.id)
        end

        it 'lists everything in All and lets the status filter work there' do
          expect(ids(view(captain_tab: 'all'))).to match_array(ids(view))
          expect(ids(view(captain_tab: 'all', status: 'resolved'))).to contain_exactly(resolved_by_captain.id, resolved_by_person.id)
        end

        it 'does not tell a person who is merely assigned apart from one who wrote: both passed it on' do
          expect(ids(view(captain_tab: 'passed'))).to include(taken.id)
          expect(ids(view(captain_tab: 'all'))).to include(taken.id, resolved_by_person.id)
        end

        it 'drops a handed-over conversation from Passed once it is resolved, and brings it back when reopened' do
          expect(ids(view(captain_tab: 'passed'))).not_to include(resolved_by_person.id)
          expect(ids(view(captain_tab: 'resolved'))).not_to include(resolved_by_person.id)

          taken.update_columns(status: Conversation.statuses.fetch('resolved')) # rubocop:disable Rails/SkipsModelValidations
          expect(ids(view(captain_tab: 'passed'))).not_to include(taken.id)
          expect(ids(view(captain_tab: 'all'))).to include(taken.id)
          expect(taken.reload.captain_phase).to eq('closed')

          resolved_by_person.update_columns(status: Conversation.statuses.fetch('open')) # rubocop:disable Rails/SkipsModelValidations
          expect(ids(view(captain_tab: 'passed'))).to include(resolved_by_person.id)
          expect(resolved_by_person.reload.captain_phase).to eq('taken')
        end

        it 'counts the red number from the ones nobody has taken, and the grey one from the ones attended now' do
          expect(view(captain_tab: 'passed')[:count]).to include(ai_count: 1, captain_waiting_count: 1)
          expect(described_class.new(admin, { status: 'open' }).perform_meta_only[:count]).to include(ai_count: 1, captain_waiting_count: 1)
        end

        it 'keeps the other tabs inside the permissions of the agent' do
          create(:inbox_member, user: other_agent, inbox: plain_inbox)

          expect(ids(view(other_agent, captain_tab: 'passed'))).to contain_exactly(snoozed.id)
          expect(ids(view(other_agent, captain_tab: 'now'))).to be_empty
        end

        it 'gives every conversation the phase its tab shows' do
          rows = account.conversations.to_a
          phases = Conversations::MessageSummaryLoader.load(rows).transform_values { |summary| summary[:captain_phase] }

          expect(phases.slice(ai_conversation.id, escalated.id, taken.id, resolved_by_captain.id, resolved_by_person.id).values)
            .to eq(%w[now waiting taken finished closed])
          expect(rows.to_h { |row| [row.id, row.captain_phase] }).to eq(phases)
        end
      end

      it 'marks each row for the dashboard as the single conversation does' do
        rows = account.conversations.to_a
        summaries = Conversations::MessageSummaryLoader.load(rows)

        expect(rows.select { |row| summaries.fetch(row.id)[:captain_involved] }.map(&:id)).to match_array(ids(view))
        expect(rows.select(&:captain_involved?).map(&:id)).to match_array(ids(view))
      end
    end
    # rubocop:enable RSpec/MultipleMemoizedHelpers

    it 'keeps what Captain attends out of Sin asignar and lists it once it is escalated' do
      result = described_class.new(admin, { assignee_type: 'unassigned', status: 'open' }).perform

      expect(ids(result)).to contain_exactly(escalated.id, open_unassigned.id)
    end

    it 'lists no AI conversation in Sin asignar for the pending status' do
      result = described_class.new(admin, { assignee_type: 'unassigned', status: 'pending' }).perform

      expect(ids(result)).to contain_exactly(bot_owned.id)
    end

    it 'lists what Captain attends as open, and not as pending' do
      open_ids = ids(described_class.new(admin, { assignee_type: 'all', status: 'open' }).perform)
      pending_ids = ids(described_class.new(admin, { assignee_type: 'all', status: 'pending' }).perform)

      expect(open_ids).to include(ai_conversation.id, mine.id)
      expect(pending_ids).not_to include(ai_conversation.id)
      expect(pending_ids).to include(bot_owned.id)
    end

    it 'counts what Captain attends with the open conversations' do
      counts = described_class.new(admin, { status: 'open' }).perform_meta_only[:count]

      expect(counts[:all_count]).to eq(account.conversations.displayed_as('open').count)
    end

    # rubocop:disable RSpec/MultipleMemoizedHelpers
    context 'when an AgentBot owns the conversation (external bot inboxes stay as on develop)' do
      let!(:plain_bot_owned) { create_conversation(account: account, inbox: plain_inbox, status: :open, ai_assignee: agent_bot) }

      it 'keeps it in the unassigned list, as without_human_assignee does on develop' do
        result = described_class.new(admin, { assignee_type: 'unassigned', status: 'open' }).perform

        expect(ids(result)).to include(plain_bot_owned.id)
        expect(ids(result)).to match_array(account.conversations.open.without_human_assignee.pluck(:id))
      end

      it 'keeps it out of unassigned_count and inside all_count, as the fast count does on develop' do
        counts = described_class.new(admin, { status: 'open' }).perform_meta_only[:count]
        open_rows = account.conversations.displayed_as('open')

        expect(counts[:unassigned_count]).to eq(open_rows.where(assignee_id: nil, assignee_agent_bot_id: nil).count)
        expect(counts[:all_count]).to eq(open_rows.count)
      end

      it 'does not lose it from the pending list because of the Captain assistant of its inbox' do
        result = described_class.new(admin, { assignee_type: 'unassigned', status: 'pending' }).perform

        expect(ids(result)).to include(bot_owned.id)
        expect(ids(result)).not_to include(ai_conversation.id)
      end
    end
    # rubocop:enable RSpec/MultipleMemoizedHelpers

    %w[open pending].each do |status|
      it "returns counts equal to the rows of every tab for status #{status}" do
        finder = ->(extra) { described_class.new(admin, { status: status }.merge(extra)).perform }
        counts = finder.call({})[:count]

        expect(finder.call(assignee_type: 'me')[:conversations].length).to eq(counts[:mine_count])
        expect(unassigned_rows_without_bots.call(finder.call(assignee_type: 'unassigned'))).to eq(counts[:unassigned_count])
        expect(finder.call(assignee_type: 'all')[:conversations].length).to eq(counts[:all_count])
        expect(finder.call(assignee_type: 'assigned')[:conversations].length).to eq(counts[:assigned_count])
      end
    end

    it 'returns counts equal to the rows of every tab with status all' do
      finder = ->(extra) { described_class.new(admin, { status: 'all' }.merge(extra)).perform }
      counts = finder.call({})[:count]

      expect(finder.call(assignee_type: 'me')[:conversations].length).to eq(counts[:mine_count])
      expect(unassigned_rows_without_bots.call(finder.call(assignee_type: 'unassigned'))).to eq(counts[:unassigned_count])
      expect(finder.call(assignee_type: 'all')[:conversations].length).to eq(counts[:all_count])
    end

    it 'returns an ai_count with what Captain attends now, whatever view and status are browsed' do
      [{ status: 'open' }, { status: 'resolved' }, { conversation_type: 'captain', status: 'resolved' }].each do |params|
        expect(described_class.new(admin, params).perform_meta_only[:count][:ai_count]).to eq(1)
      end
    end

    it 'does not count AI conversations of inboxes the agent cannot see' do
      create(:inbox_member, user: other_agent, inbox: plain_inbox)
      account.account_users.find_by(user: other_agent).update!(role: :agent)

      counts = described_class.new(other_agent, { status: 'open' }).perform_meta_only[:count]

      expect(counts[:ai_count]).to eq(0)
    end
  end
end

require 'rails_helper'

describe ActionCableListener do
  describe '#copilot_message_created' do
    let(:event_name) { :copilot_message_created }
    let(:account) { create(:account) }
    let(:user) { create(:user, account: account) }
    let(:assistant) { create(:captain_assistant, account: account) }
    let(:copilot_thread) { create(:captain_copilot_thread, account: account, user: user, assistant: assistant) }
    let(:copilot_message) { create(:captain_copilot_message, copilot_thread: copilot_thread) }
    let(:event) { Events::Base.new(event_name, Time.zone.now, copilot_message: copilot_message) }
    let(:listener) { described_class.instance }

    it 'broadcasts message to the user' do
      expect(ActionCableBroadcastJob).to receive(:perform_later).with(
        [user.pubsub_token],
        'copilot.message.created',
        copilot_message.push_event_data.merge(account_id: account.id)
      )

      listener.copilot_message_created(event)
    end
  end

  describe '#copilot_message_updated' do
    it 'broadcasts a stopped message only to its thread owner and account' do
      thread = create(:captain_copilot_thread)
      message = create(:captain_copilot_message, copilot_thread: thread, message: { content: 'Help', status: 'stopped' })
      event = Events::Base.new(:copilot_message_updated, Time.current, copilot_message: message)
      expect(ActionCableBroadcastJob).to receive(:perform_later).with(
        [thread.user.pubsub_token], 'copilot.message.updated', message.push_event_data.merge(account_id: thread.account_id)
      )
      described_class.instance.copilot_message_updated(event)
    end
  end

  describe 'conversation events for agents with a custom role' do
    let(:listener) { described_class.instance }
    let(:account) { create(:account) }
    let(:inbox) { create(:inbox, account: account) }
    let!(:admin) { create(:user, account: account, role: :administrator) }
    let(:agent) { create(:user, account: account, role: :agent) }
    let(:other_agent) { create(:user, account: account, role: :agent) }
    let!(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: other_agent) }

    before do
      create(:inbox_member, inbox: inbox, user: agent)
      create(:inbox_member, inbox: inbox, user: other_agent)
      conversation.inbox.reload
      Current.user = nil
    end

    def assign_custom_role(permissions)
      custom_role = create(:custom_role, account: account, permissions: permissions)
      AccountUser.find_by(account: account, user: agent).update!(custom_role: custom_role)
    end

    def conversation_event(name, **data)
      Events::Base.new(name, Time.zone.now, conversation: conversation.reload, **data)
    end

    def message_event
      message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming)
      Events::Base.new(:'message.created', Time.zone.now, message: message)
    end

    def assignment_change_event(assignee)
      conversation.update!(assignee: assignee)
      Events::Base.new(:'assignee.changed', Time.zone.now, conversation: conversation, changed_attributes: conversation.previous_changes)
    end

    def recipients_for
      tokens = []
      allow(ActionCableBroadcastJob).to receive(:perform_later) { |members, *| tokens.concat(members) }
      yield
      tokens
    end

    context 'without a custom role' do
      it 'sends message events to every inbox agent' do
        event = message_event

        expect(recipients_for { listener.message_created(event) })
          .to contain_exactly(agent.pubsub_token, other_agent.pubsub_token, admin.pubsub_token)
      end
    end

    context 'with conversation_participating_manage' do
      before { assign_custom_role(['conversation_participating_manage']) }

      it 'skips the agent for conversations they do not participate in' do
        message = message_event
        updated = conversation_event(:'conversation.updated')
        typing = conversation_event(:'conversation.typing_on', user: other_agent)

        recipients = recipients_for do
          listener.message_created(message)
          listener.first_reply_created(message)
          listener.conversation_updated(updated)
          listener.assignee_changed(updated)
          listener.conversation_typing_on(typing)
        end

        expect(recipients).not_to include(agent.pubsub_token)
        expect(recipients).to include(other_agent.pubsub_token, admin.pubsub_token)
      end

      it 'sends events to the agent when they participate in the conversation' do
        create(:conversation_participant, conversation: conversation, user: agent)
        event = message_event

        expect(recipients_for { listener.message_created(event) }).to include(agent.pubsub_token)
      end

      it 'sends the assignment event to the agent once the conversation is assigned to them' do
        conversation.update!(assignee: agent)
        event = conversation_event(:'assignee.changed')

        expect(recipients_for { listener.assignee_changed(event) }).to include(agent.pubsub_token)
      end

      it 'sends the assignment event to the agent when the conversation is assigned away from them' do
        conversation.update!(assignee: agent)
        event = assignment_change_event(other_agent)

        expect(recipients_for { listener.assignee_changed(event) }).to include(agent.pubsub_token)
      end

      it 'does not send the assignment event when the agent could not open the conversation before' do
        event = assignment_change_event(admin)

        expect(recipients_for { listener.assignee_changed(event) }).not_to include(agent.pubsub_token)
      end

      it 'enforces note permission for user and team mentions, including participants' do
        bystander = create(:user, account: account, role: :agent)
        create(:inbox_member, inbox: inbox, user: bystander)
        custom_role = AccountUser.find_by(account: account, user: agent).custom_role
        AccountUser.find_by(account: account, user: bystander).update!(custom_role: custom_role)
        note = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                                private: true, sender: other_agent, content: "Hi [@Agent](mention://user/#{agent.id}/Agent)")
        event = Events::Base.new(:'message.created', Time.zone.now, message: note)

        recipients = recipients_for { listener.message_created(event) }

        expect(recipients).not_to include(agent.pubsub_token, bystander.pubsub_token)

        create(:conversation_participant, conversation: conversation, user: agent)
        expect(recipients_for { listener.message_created(event) }).not_to include(agent.pubsub_token)

        team = create(:team, account: account)
        create(:team_member, team: team, user: agent)
        note.update!(content: "Hi [@Team](mention://team/#{team.id}/Team)")
        expect(recipients_for { listener.message_created(event) }).not_to include(agent.pubsub_token)

        conversation.update!(team: team)
        expect(recipients_for { listener.message_created(event) }).to include(agent.pubsub_token)
      end

      it 'sends a single broadcast for a message without a mention' do
        event = message_event

        expect(ActionCableBroadcastJob).to receive(:perform_later).once
        listener.message_created(event)
      end
    end

    context 'with conversation_unassigned_manage' do
      before { assign_custom_role(['conversation_unassigned_manage']) }

      it 'skips the agent for conversations assigned to someone else' do
        event = message_event

        expect(recipients_for { listener.message_created(event) }).not_to include(agent.pubsub_token)
      end

      it 'sends the assignment event when an unassigned conversation is assigned to someone else' do
        conversation.update!(assignee: nil)
        event = assignment_change_event(other_agent)

        expect(recipients_for { listener.assignee_changed(event) }).to include(agent.pubsub_token)
      end

      it 'sends events for unassigned conversations' do
        conversation.update!(assignee: nil)
        event = conversation_event(:'conversation.created')

        expect(recipients_for { listener.conversation_created(event) }).to include(agent.pubsub_token)
      end
    end

    context 'with conversation_manage' do
      before { assign_custom_role(['conversation_manage']) }

      it 'sends events for every inbox conversation' do
        event = message_event

        expect(recipients_for { listener.message_created(event) }).to include(agent.pubsub_token)
      end
    end

    context 'without any conversation permission' do
      before { assign_custom_role(['contact_manage']) }

      it 'skips the agent even for conversations assigned to them' do
        conversation.update!(assignee: agent)
        event = message_event

        expect(recipients_for { listener.message_created(event) }).not_to include(agent.pubsub_token)
      end
    end
  end

  describe '#conversation_label_suggestion_changed' do
    let(:account) { create(:account) }
    let(:inbox) { create(:inbox, account: account) }
    let!(:agent) { create(:user, account: account, role: :agent) }
    let!(:outsider) { create(:user, account: account, role: :agent) }
    let!(:admin) { create(:user, account: account, role: :administrator) }
    let(:conversation) { create(:conversation, account: account, inbox: inbox) }

    before { create(:inbox_member, user: agent, inbox: inbox) }

    it 'reaches the inbox members and the administrators of the account, with the proposal and nothing else' do
      payload = { label_id: 4, confidence: 0.9 }
      event = Events::Base.new(LabelLearning::Broadcast::EVENT.tr('.', '_'), Time.zone.now, conversation: conversation, label_suggestion: payload)

      expect(ActionCableBroadcastJob).to receive(:perform_later) do |tokens, name, data|
        expect(tokens).to contain_exactly(agent.pubsub_token, admin.pubsub_token)
        expect(tokens).not_to include(outsider.pubsub_token)
        expect(name).to eq('conversation.label_suggestion_changed')
        expect(data).to eq(id: conversation.display_id, inbox_id: inbox.id, label_suggestion: payload, account_id: account.id)
      end

      described_class.instance.conversation_label_suggestion_changed(event)
    end
  end
end

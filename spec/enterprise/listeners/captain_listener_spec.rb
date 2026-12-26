require 'rails_helper'

describe CaptainListener do
  let(:listener) { described_class.instance }
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:user) { create(:user, account: account) }
  let(:assistant) { create(:captain_assistant, account: account, config: { feature_memory: true, feature_faq: true }) }

  describe '#conversation_resolved' do
    let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: user) }

    let(:event_name) { :conversation_resolved }
    let(:event) { Events::Base.new(event_name, Time.zone.now.change(usec: 0), conversation: conversation) }

    before do
      account.enable_features!('captain_integration')
      create(:captain_inbox, captain_assistant: assistant, inbox: inbox)
    end

    context 'when feature_memory is enabled' do
      before do
        assistant.config['feature_memory'] = true
        assistant.config['feature_faq'] = false
        assistant.save!
      end

      it 'generates and updates notes' do
        expect(Captain::Llm::ContactNotesService)
          .to receive(:new)
          .with(assistant, conversation)
          .and_return(instance_double(Captain::Llm::ContactNotesService, generate_and_update_notes: nil))
        expect(Captain::Llm::ConversationFaqJob).not_to receive(:perform_later)

        listener.conversation_resolved(event)
      end
    end

    context 'when feature_faq is enabled' do
      before do
        assistant.config['feature_faq'] = true
        assistant.config['feature_memory'] = false
        assistant.save!
      end

      it 'enqueues FAQ suggestion generation' do
        expect(Captain::Llm::ConversationFaqJob).to receive(:perform_later).with(conversation, assistant)
        expect(Captain::Llm::ContactNotesService).not_to receive(:new)

        listener.conversation_resolved(event)
      end
    end

    it 'records the resolution on an existing V2 outcome' do
      assistant.update!(config: {})
      outcome = create(
        :conversation_outcome,
        account: account,
        assistant: assistant,
        conversation: conversation,
        inbox: inbox,
        started_at: 10.minutes.ago
      )
      captain_reply = create(
        :message,
        account: account,
        inbox: inbox,
        conversation: conversation,
        sender: assistant,
        message_type: :outgoing,
        created_at: 5.minutes.ago.change(usec: 0)
      )

      listener.conversation_resolved(event)

      expect(outcome.reload).to have_attributes(
        captain_reply_count: 1,
        first_captain_reply_at: captain_reply.created_at,
        resolved_at: event.timestamp
      )
    end
  end

  describe '#message_updated' do
    let(:conversation) { create(:conversation, account: account, inbox: inbox) }
    let!(:outcome) do
      create(
        :conversation_outcome,
        account: account,
        assistant: assistant,
        conversation: conversation,
        inbox: inbox
      )
    end

    it 'records a submitted CSAT response' do
      message = create(
        :message,
        account: account,
        inbox: inbox,
        conversation: conversation,
        content_type: :input_csat,
        message_type: :outgoing
      )
      response = create(
        :csat_survey_response,
        account: account,
        conversation: conversation,
        contact: conversation.contact,
        message: message,
        rating: 5
      )
      event = Events::Base.new(:message_updated, Time.current, message: message)

      listener.message_updated(event)

      expect(outcome.reload).to have_attributes(
        csat_rating: 5,
        csat_received_at: response.created_at
      )
    end
  end

  describe '#message_created (label proposals)' do
    let(:account) { learning_account }
    let(:inbox) { create(:inbox, account: account, channel: create(:channel_widget, account: account)) }

    def event_for(message)
      Events::Base.new(:message_created, Time.zone.now.change(usec: 0), message: message)
    end

    def customer_message
      chat = proposable_chat(account, 'alpha')
      create(:message, account: account, conversation: chat, inbox: chat.inbox, message_type: :incoming, content: 'hola alpha otra vez')
    end

    before { allow(Llm::Config).to receive(:api_key_configured?).and_return(true) }

    it 'does nothing at all when the switch is off' do
      message = customer_message

      expect(LabelLearning::Suggester).not_to receive(:work_to_do?)
      expect { listener.message_created(event_for(message)) }.not_to have_enqueued_job(LabelLearning::SuggestJob)
    end

    it 'queues one low-priority job when the switch is on and the chat is open and unlabelled' do
      account.update!(label_suggestion_mode: 'all')
      message = customer_message

      expect { listener.message_created(event_for(message)) }
        .to have_enqueued_job(LabelLearning::SuggestJob).with(message.conversation_id).on_queue('low')
    end

    it 'ignores what the team writes and private notes' do
      account.update!(label_suggestion_mode: 'all')
      chat = proposable_chat(account, 'alpha')
      reply = create(:message, account: account, conversation: chat, inbox: chat.inbox, message_type: :outgoing, content: 'respuesta')
      note = create(:message, account: account, conversation: chat, inbox: chat.inbox, message_type: :incoming, private: true, content: 'nota')

      expect { [reply, note].each { |m| listener.message_created(event_for(m)) } }.not_to have_enqueued_job(LabelLearning::SuggestJob)
    end

    it 'does not queue again for a chat that was already looked at' do
      account.update!(label_suggestion_mode: 'all')
      message = customer_message
      LabelLearning::Suggestion.create!(account: account, conversation: message.conversation, status: :dismissed, label_id: nil,
                                        calculated_at: Time.current)

      expect { listener.message_created(event_for(message)) }.not_to have_enqueued_job(LabelLearning::SuggestJob)
    end
  end
end

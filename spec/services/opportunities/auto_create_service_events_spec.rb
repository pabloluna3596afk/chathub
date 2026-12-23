require 'rails_helper'

RSpec.describe Opportunities::AutoCreateService do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:stage) { create(:pipeline_stage, :new, account: account) }
  let(:reply_stage) { create(:pipeline_stage, account: account, system_key: 'in_conversation', position: 1) }
  let(:quote_stage) { create(:pipeline_stage, account: account, position: 2) }
  let(:incoming) { create(:message, account: account, inbox: conversation.inbox, conversation: conversation, sender: conversation.contact) }
  let(:listener) { OpportunityListener.instance }

  before do
    account.enable_features!('sales_pipeline')
    stage
    account.update!(pipeline_auto_create_inbox_ids: [conversation.inbox_id], pipeline_reentry_days: 7)
  end

  after { Current.reset }

  describe Opportunities::AutoCreateService do
    it 'creates once from a public incoming and inherits the conversation owner' do
      owner = create(:user, account: account)
      conversation.update!(assignee: owner)
      incoming
      service = described_class.new(conversation: conversation, message: incoming)
      opportunity = service.perform
      expect(service.perform).to be_nil
      expect(opportunity).to have_attributes(source: 'organic', assignee: owner, conversation: conversation, pipeline_stage: stage)
      expect(opportunity.stage_changes.sole).to have_attributes(actor_type: 'system', reason: 'created')
    end

    it 'does not create for an empty conversation, excluded inbox, or disabled account' do
      expect(described_class.new(conversation: conversation).perform).to be_nil
      incoming
      account.update!(pipeline_auto_create_inbox_ids: [])
      expect(described_class.new(conversation: conversation, message: incoming).perform).to be_nil
      account.update!(pipeline_auto_create_inbox_ids: [conversation.inbox_id])
      account.disable_features!('sales_pipeline')
      expect(described_class.new(conversation: conversation, message: incoming).perform).to be_nil
    end

    it 'requires strictly more than the reentry interval and preserves the closed sale' do
      won = create(:pipeline_stage, :won, account: account, position: 3)
      previous = create(:opportunity, account: account, contact: conversation.contact, pipeline_stage: won, status: 'won', closed_at: Time.current)
      incoming
      now = Time.current.change(usec: 0)
      previous.update!(closed_at: now - 7.days)
      travel_to(now) { expect(described_class.new(conversation: conversation, message: incoming).perform).to be_nil }
      travel_to(now + 1.second) do
        opportunity = described_class.new(conversation: conversation, message: incoming).perform
        expect(opportunity).to have_attributes(source: 'repeat', pipeline_stage: stage)
        expect(opportunity.id).not_to eq(previous.id)
      end
      expect(previous.reload.status).to eq('won')
    end

    it 'handles the existing open opportunity exception without hiding other failures' do
      incoming
      allow(Opportunities::CreateService).to receive(:new).and_raise(CustomExceptions::OpenOpportunityExists.new(8))
      expect(described_class.new(conversation: conversation, message: incoming).perform).to be_nil
      allow(Opportunities::CreateService).to receive(:new).and_raise(ArgumentError, 'configuration')
      expect { described_class.new(conversation: conversation, message: incoming).perform }.to raise_error(ArgumentError, 'configuration')
    end
  end

  describe Opportunities::ActivityMessage do
    it 'writes the activity in the account language although the job runs in the default locale' do
      account.update!(locale: 'es')
      allow(Conversations::ActivityMessageJob).to receive(:perform_later)
      opportunity = I18n.with_locale(:en) { Opportunities::AutoCreateService.new(conversation: conversation, message: incoming).perform }
      I18n.with_locale(:en) do
        Opportunities::MoveService.new(opportunity: opportunity, stage: reply_stage, reason: 'first_reply', actor_type: 'system').perform
      end

      expect(Conversations::ActivityMessageJob).to have_received(:perform_later)
        .with(conversation, hash_including(content: "Se creó una oportunidad de venta en \"#{stage.name}\""))
      expect(Conversations::ActivityMessageJob).to have_received(:perform_later)
        .with(conversation, hash_including(content: "La venta pasó a \"#{reply_stage.name}\" automáticamente"))
    end
  end

  describe Opportunities::SourceResolver do
    it 'does not load customer messages that carry no referral' do
      incoming
      referral = create(:message, account: account, inbox: conversation.inbox, conversation: conversation,
                                  sender: conversation.contact, content_attributes: { referral: { headline: 'Summer' } })
      loaded = []
      subscriber = ActiveSupport::Notifications.subscribe('instantiation.active_record') do |*, payload|
        loaded << payload[:record_count] if payload[:class_name] == 'Message'
      end
      expect(described_class.new(conversation: conversation).perform).to eq(['ad', { 'headline' => 'Summer' }])
      expect(loaded.sum).to eq(1)
      expect(referral).to be_persisted
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    it 'uses campaign attribution before referral and keeps only documented referral fields' do
      campaign = create(:campaign, account: account, inbox: conversation.inbox)
      conversation.update!(campaign: campaign)
      incoming.update!(content_attributes: { referral: { headline: 'Summer', source_id: '123', private_field: 'excluded' } })
      expect(described_class.new(conversation: conversation).perform).to eq(['campaign', { campaign_id: campaign.id, title: campaign.title }])
      conversation.update!(campaign: nil)
      expect(described_class.new(conversation: conversation).perform).to eq(['ad', { 'headline' => 'Summer', 'source_id' => '123' }])
    end
  end

  describe OpportunityListener do
    it 'records a Captain first reply without creating another customer message' do
      opportunity = Opportunities::AutoCreateService.new(conversation: conversation, message: incoming).perform
      reply_stage
      assistant = create(:captain_assistant, account: account)
      reply = create(:message, account: account, inbox: conversation.inbox, conversation: conversation,
                               sender: assistant, message_type: :outgoing)

      expect do
        listener.message_created(Events::Base.new('message.created', Time.current, message: reply))
      end.not_to change(Message, :count)
      expect(opportunity.reload.pipeline_stage).to eq(reply_stage)
      expect(opportunity.stage_changes.order(:id).last).to have_attributes(actor_type: 'captain', reason: 'first_reply')
    end

    it 'enriches a late referral only on the organic sale originating in that conversation' do
      opportunity = Opportunities::AutoCreateService.new(conversation: conversation, message: incoming).perform
      referral = create(:message, account: account, inbox: conversation.inbox, conversation: conversation,
                                  sender: conversation.contact, content_attributes: { referral: { headline: 'Summer' } })
      listener.message_created(Events::Base.new('message.created', Time.current, message: referral))
      expect(opportunity.reload).to have_attributes(source: 'ad', source_details: { 'headline' => 'Summer' })
      expect(opportunity.stage_changes.count).to eq(1)
      opportunity.update!(source: 'manual', source_details: {})
      listener.message_created(Events::Base.new('message.created', Time.current, message: referral))
      expect(opportunity.reload.source).to eq('manual')
    end

    it 'counts a public user reply but excludes private notes and persisted automation, flow and echo sources' do
      opportunity = Opportunities::AutoCreateService.new(conversation: conversation, message: incoming).perform
      reply_stage
      user = create(:user, account: account)
      reply = create(:message, account: account, inbox: conversation.inbox, conversation: conversation, sender: user, message_type: :outgoing)
      [{ private: true }, { private: false, content_attributes: { message_source: { type: 'automation' } } },
       { content_attributes: { message_source: { type: 'flow' } } }, { content_attributes: { external_echo: true } }].each do |attributes|
        reply.update!(attributes)
        listener.message_created(Events::Base.new('message.created', Time.current, message: reply))
        expect(opportunity.reload.pipeline_stage).to eq(stage)
      end
      reply.update!(private: false, content_attributes: {})
      listener.message_created(Events::Base.new('message.created', Time.current, message: reply))
      expect(opportunity.reload.pipeline_stage).to eq(reply_stage)
      expect(opportunity.stage_changes.order(:id).last).to have_attributes(actor_type: 'system', reason: 'first_reply')
    end
  end

  describe Opportunities::MoveService do
    let(:opportunity) { create(:opportunity, account: account, contact: conversation.contact, conversation: conversation, pipeline_stage: stage) }

    it 'defers the stage event and retains its actor after Current changes' do
      opportunity
      quote_stage
      user = create(:user, account: account)
      callbacks = []
      allow(ActiveRecord).to receive(:after_all_transactions_commit) { |&callback| callbacks << callback }
      allow(Rails.configuration.dispatcher).to receive(:dispatch)
      allow(Conversations::ActivityMessageJob).to receive(:perform_later)
      Current.executed_by = user

      described_class.new(opportunity: opportunity, stage: quote_stage, user: user, reason: 'manual').perform
      expect(Rails.configuration.dispatcher).not_to have_received(:dispatch)
      Current.reset
      callbacks.each(&:call)

      expect(Rails.configuration.dispatcher).to have_received(:dispatch).with(
        Events::Types::OPPORTUNITY_STAGE_CHANGED, anything,
        hash_including(performed_by: user, conversation: conversation, opportunity: opportunity)
      )
    end

    it 'suppresses automation recursion after commit while preserving the update and activity' do
      opportunity
      quote_stage
      rule = create(:automation_rule, account: account)
      callbacks = []
      allow(ActiveRecord).to receive(:after_all_transactions_commit) { |&callback| callbacks << callback }
      allow(Rails.configuration.dispatcher).to receive(:dispatch)
      allow(Conversations::ActivityMessageJob).to receive(:perform_later)
      Current.executed_by = rule

      described_class.new(opportunity: opportunity, stage: quote_stage, reason: 'automation',
                          actor_type: 'automation', automation_rule_id: rule.id).perform
      Current.reset
      callbacks.each(&:call)

      expect(Rails.configuration.dispatcher).not_to have_received(:dispatch).with(Events::Types::OPPORTUNITY_STAGE_CHANGED, anything, anything)
      expect(Rails.configuration.dispatcher).to have_received(:dispatch).with(Events::Types::OPPORTUNITY_UPDATED, anything, anything)
      expect(Conversations::ActivityMessageJob).to have_received(:perform_later)
    end

    it 'preserves a manual advance, never moves backwards automatically and skips duplicate stages' do
      user = create(:user, account: account)
      described_class.new(opportunity: opportunity, stage: quote_stage, user: user, reason: 'manual').perform
      history_count = opportunity.stage_changes.count
      described_class.new(opportunity: opportunity, stage: reply_stage, reason: 'first_reply', actor_type: 'system').perform
      described_class.new(opportunity: opportunity, stage: reply_stage, reason: 'appointment', actor_type: 'system').perform
      described_class.new(opportunity: opportunity, stage: quote_stage, reason: 'appointment', actor_type: 'system').perform
      expect(opportunity.reload.pipeline_stage).to eq(quote_stage)
      expect(opportunity.stage_changes.count).to eq(history_count)
    end

    it 'allows an explicit automation rule to move backwards with its actor recorded' do
      opportunity.update!(pipeline_stage: quote_stage)
      rule = create(:automation_rule, account: account)
      described_class.new(opportunity: opportunity, stage: stage, reason: 'automation', actor_type: 'automation', automation_rule_id: rule.id).perform
      expect(opportunity.reload.pipeline_stage).to eq(stage)
      expect(opportunity.stage_changes.sole).to have_attributes(actor_type: 'automation', automation_rule_id: rule.id)
    end

    it 'does not move with the feature disabled or reopen a closed sale' do
      won = create(:pipeline_stage, :won, account: account, position: 3)
      opportunity.update!(pipeline_stage: won, status: 'won', closed_at: Time.current)
      described_class.new(opportunity: opportunity, stage: reply_stage, reason: 'first_reply', actor_type: 'system').perform
      expect(opportunity.reload.status).to eq('won')
      opportunity.update!(pipeline_stage: stage, status: 'open', closed_at: nil)
      account.disable_features!('sales_pipeline')
      described_class.new(opportunity: opportunity, stage: reply_stage, reason: 'appointment', actor_type: 'system').perform
      expect(opportunity.reload.pipeline_stage).to eq(stage)
    end
  end

  describe Opportunities::AppointmentStageJob do
    it 'moves forward on creation and ignores cancellation, deleted events, and subsequent updates' do
      opportunity = Opportunities::AutoCreateService.new(conversation: conversation, message: incoming).perform
      account.update!(pipeline_appointment_stage_id: quote_stage.id)
      event = create(:calendar_event, account: account, contact: conversation.contact)
      described_class.perform_now(event.id)
      expect(opportunity.reload.pipeline_stage).to eq(quote_stage)
      opportunity.update!(pipeline_stage: stage)
      event.update!(appointment_status: 'cancelled')
      described_class.perform_now(event.id)
      expect(opportunity.reload.pipeline_stage).to eq(stage)
      described_class.perform_now(-1)
      account.update!(pipeline_appointment_stage_id: 2_000_000_000)
      expect { described_class.perform_now(event.id) }.not_to raise_error
      account.disable_features!('sales_pipeline')
      event.update!(appointment_status: 'confirmed')
      described_class.perform_now(event.id)
      expect(opportunity.reload.pipeline_stage).to eq(stage)
    end
  end
end

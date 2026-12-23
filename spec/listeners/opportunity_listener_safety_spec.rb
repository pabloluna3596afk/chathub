require 'rails_helper'

RSpec.describe OpportunityListener do
  let(:account) { create(:account) }

  it 'continues webhooks, Flows and notifications after a sales listener failure in production' do
    account.enable_features!('sales_pipeline')
    create(:pipeline_stage, account: account)
    conversation = create(:conversation, account: account)
    message = build(:message, account: account, conversation: conversation, sender: conversation.contact, message_type: :incoming)
    failure = RuntimeError.new('sales failed')
    service = instance_double(Opportunities::AutoCreateService)
    allow(Opportunities::AutoCreateService).to receive(:new).and_return(service)
    allow(service).to receive(:perform).and_raise(failure)
    tracker = instance_double(ChatwootExceptionTracker, capture_exception: nil)
    allow(ChatwootExceptionTracker).to receive(:new).with(failure, account: account).and_return(tracker)
    automation = instance_double(AutomationRuleListener, message_created: nil)
    webhook = instance_double(WebhookListener, message_created: nil)
    flow = instance_double(FlowListener, message_created: nil)
    notification = instance_double(NotificationListener, message_created: nil)
    dispatcher = AsyncDispatcher.new
    allow(dispatcher).to receive(:listeners).and_return([automation, described_class.instance, webhook, flow, notification])
    dispatcher.load_listeners
    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new('production'))

    dispatcher.publish_event(Events::Types::MESSAGE_CREATED, Time.current, message: message)

    expect([automation, webhook, flow, notification]).to all(have_received(:message_created).once)
    expect(tracker).to have_received(:capture_exception).once
  end

  it 'keeps sales programming errors visible in tests' do
    account.enable_features!('sales_pipeline')
    create(:pipeline_stage, account: account)
    conversation = create(:conversation, account: account)
    allow(Opportunities::AutoCreateService).to receive(:new).and_raise(NoMethodError, 'programming error')

    event = Events::Base.new(Events::Types::CONVERSATION_CREATED, Time.current, conversation: conversation)
    expect { described_class.instance.conversation_created(event) }.to raise_error(NoMethodError, 'programming error')
  end

  it 'adds zero SQL queries for a message in an account without Sales' do
    account.disable_features!('sales_pipeline')
    message = build(:message, account: account)
    event = Events::Base.new(Events::Types::MESSAGE_CREATED, Time.current, message: message)
    queries = []
    subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*_event, payload|
      queries << payload[:sql] unless payload[:cached] || payload[:name].to_s.match?(/SCHEMA|TRANSACTION/)
    end
    described_class.instance.message_created(event)
    expect(queries).to eq([])
    RSpec.configuration.reporter.message("SALES_DISABLED_QUERIES=#{queries.length}")
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  it 'removes an agent even when an assigned opportunity contains invalid data' do
    membership = create(:account_user, account: account)
    stage = create(:pipeline_stage, account: account)
    opportunity = create(:opportunity, account: account, pipeline_stage: stage, assignee: membership.user)
    opportunity.update_columns(currency: 'INVALID') # rubocop:disable Rails/SkipsModelValidations

    expect { membership.destroy! }.not_to raise_error
    expect(opportunity.reload.assignee_id).to be_nil
    expect(AccountUser.exists?(membership.id)).to be(false)
  end

  it 'publishes exactly one card deletion when a contact is deleted' do
    account.enable_features!('sales_pipeline')
    opportunity = create(:opportunity, account: account, pipeline_stage: create(:pipeline_stage, account: account))
    allow(Rails.configuration.dispatcher).to receive(:dispatch)

    opportunity.contact.destroy!

    expect(Rails.configuration.dispatcher).to have_received(:dispatch).with(
      Events::Types::OPPORTUNITY_DELETED, anything, opportunity: opportunity, account: account
    ).once
  end

  it 'removes deleted inboxes from automatic creation settings' do
    inbox = create(:inbox, account: account)
    remaining = create(:inbox, account: account)
    account.update!(pipeline_auto_create_inbox_ids: [inbox.id, remaining.id])

    inbox.destroy!

    expect(account.reload.pipeline_auto_create_inbox_ids).to eq([remaining.id])
  end

  it 'reactivates a pipeline after cleaning previously orphaned inbox ids' do
    Pipelines::ActivateService.new(account: account).perform
    inbox = create(:inbox, account: account)
    account.update!(pipeline_auto_create_inbox_ids: [inbox.id, 2_000_000_000])

    expect { Pipelines::ActivateService.new(account: account).perform }.not_to raise_error
    expect(account.reload.pipeline_auto_create_inbox_ids).to eq([inbox.id])
  end
end

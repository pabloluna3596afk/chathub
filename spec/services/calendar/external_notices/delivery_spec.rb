require 'rails_helper'

RSpec.describe Calendar::ExternalNotices::Delivery do
  let!(:account) do
    create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil').tap { |record| record.enable_features!('calendar_integration') }
  end
  let!(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
  end
  let!(:connection) { create(:calendar_connection, account: account) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:resource) do
    account.calendar_resources.create!(name: 'Ana', kind: 'external', phone_number: '+593991234567', calendar_connection_calendar: calendar,
                                       external_inbox: channel.inbox, external_notices_enabled: true)
  end
  let(:conversation) { create(:conversation, account: account) }
  let(:event) do
    account.calendar_events.create!(calendar_connection: connection, external_calendar_id: 'doctor', google_event_id: 'g-1', summary: 'Consulta',
                                    start_at: Time.iso8601('2030-01-15T10:00:00-05:00'), end_at: Time.iso8601('2030-01-15T10:30:00-05:00'),
                                    calendar_resource: resource, conversation: conversation, contact: conversation.contact)
  end
  let(:notice) do
    event
    resource.external_notices.order(:id).last
  end
  let(:reply) do
    { id: "wamid.#{SecureRandom.uuid}", from: '593991234567', timestamp: Time.current.to_i.to_s, type: 'interactive',
      interactive: { type: 'button_reply', button_reply: { id: "calendar-external:#{notice.reply_token}:decline", title: 'No puedo' } } }
  end
  let(:provider) { instance_double(Whatsapp::Providers::WhatsappCloudService) }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(provider)
    allow(channel.inbox.channel).to receive(:provider_service).and_return(provider)
    allow(provider).to receive(:send_message).and_return('wamid.SENT')
    allow(provider).to receive(:send_template).and_return('wamid.TEMPLATE')
  end

  it 'starts all switches off' do
    other = account.calendar_resources.create!(name: 'Other', kind: 'external', calendar_connection_calendar: calendar)
    expect(other).to have_attributes(external_notices_enabled: false, external_paid_templates: false, external_daily_agenda: false)
  end

  it 'R2 rejects an old reply after the customer or conversation changes' do
    old_reply = reply.deep_dup
    replacement = create(:conversation, account: account)
    event.update!(contact: replacement.contact, conversation: replacement)
    Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: old_reply).perform
    expect(notice.reload.answer).to be_nil
    expect(replacement.messages.where(private: true)).to be_empty
  end

  %w[agenda daily].product([:move, :cancel]).each do |kind, change|
    it "R3 skips a queued #{kind} after an appointment #{change}" do
      travel_to(Time.iso8601('2030-01-15T07:00:00-05:00'))
      event
      resource.update!(external_daily_agenda: true)
      queued = Calendar::ExternalNotices::Scheduler.agenda(resource, key: "r3-#{kind}-#{change}", requested: kind == 'agenda')
      expect(queued.current?).to be(true)
      resource.update!(external_last_incoming_at: 1.hour.ago)
      if change == :move
        event.update!(start_at: event.start_at + 1.day, end_at: event.end_at + 1.day)
      else
        event.update!(appointment_status: 'cancelled', deleted_at: Time.current)
      end
      described_class.new(queued).perform
      expect(provider).not_to have_received(:send_template)
      if kind == 'agenda'
        expect(queued.reload.status).to eq('sent')
        expect(queued.outgoing_content).to include('No tienes citas')
      else
        expect(queued.reload.status).to eq('skipped')
        expect(provider).not_to have_received(:send_message)
      end
    end
  end

  it 'honors a daily agenda opt-out while its notice waits in the queue' do
    travel_to(Time.iso8601('2030-01-15T07:00:00-05:00'))
    event
    resource.update!(external_daily_agenda: true, external_last_incoming_at: 1.hour.ago)
    queued = Calendar::ExternalNotices::Scheduler.agenda(resource, key: 'daily-opt-out')
    resource.update!(external_daily_agenda: false)
    described_class.new(queued).perform
    expect(queued.reload.status).to eq('skipped')
    expect(provider).not_to have_received(:send_message)
    expect(provider).not_to have_received(:send_template)
  end

  %w[resolved pending].each do |status|
    it "R4 preserves a #{status} customer conversation when the external declines" do
      notice
      conversation.update!(status: status)
      Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: reply).perform
      expect(conversation.reload.status).to eq(status)
      expect(event.reload.discarded?).to be(false)
      expect(notice.reload.answer).to eq('decline')
      expect(conversation.messages.where(private: true).count).to eq(1)
    end
  end

  it 'captures a new appointment with exact action tokens and no customer conversation for the external' do
    counts = [Contact.count, Conversation.count]
    conversation
    expected_counts = [Contact.count, Conversation.count]
    expect(notice.kind).to eq('booking')
    expect(notice.snapshot.fetch('body')).to include(conversation.contact.name)
    expect(notice.snapshot['items'].pluck('value')).to include("calendar-external:#{notice.reply_token}:decline")
    expect([Contact.count, Conversation.count]).to eq(expected_counts)
    expect(expected_counts.first).to be >= counts.first
  end

  it 'uses normal messages within 24 hours and sends only once on retries' do
    resource.update!(external_last_incoming_at: 1.hour.ago)
    notice.inbox.channel = channel
    allow(channel).to receive(:provider_service).and_return(provider)
    2.times { described_class.new(notice).perform }
    expect(notice.reload.status).to eq('sent')
    expect(provider).to have_received(:send_message).once
    expect(provider).not_to have_received(:send_template)
  end

  it 'does not send outside the window without paid opt-in and approval' do
    described_class.new(notice).perform
    expect(notice.reload.status).to eq('skipped')
    expect(provider).not_to have_received(:send_message)
    expect(provider).not_to have_received(:send_template)
  end

  it 'renders a normal interactive message through the existing Cloud provider' do
    allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_call_original
    resource.update!(external_last_incoming_at: 1.hour.ago)
    outbound = stub_request(:post, %r{graph.facebook.com/.+/messages}).with do |request|
      body = JSON.parse(request.body)
      body['to'] == '593991234567' && body['type'] == 'interactive' &&
        body.dig('interactive', 'action', 'buttons', 1, 'reply', 'id') == "calendar-external:#{notice.reply_token}:decline"
    end.to_return(status: 200, body: { messages: [{ id: 'wamid.REAL_ADAPTER' }] }.to_json, headers: { 'Content-Type' => 'application/json' })
    described_class.new(notice).perform
    expect(outbound).to have_been_requested.once
    expect(notice.reload.source_id).to eq('wamid.REAL_ADAPTER')
  end

  it 'uses only an approved exact utility template outside the window after paid opt-in' do
    resource.update!(external_paid_templates: true)
    definition = Calendar::ExternalNotices::Templates.definition('booking', account).deep_stringify_keys.merge('status' => 'APPROVED')
    channel.update!(message_templates: [definition])
    described_class.new(notice).perform
    expect(notice.reload.status).to eq('sent')
    expect(provider).to have_received(:send_template).with('593991234567', hash_including(name: 'cita_externo_nueva'),
                                                           kind_of(CalendarExternalNotice))
    expect(provider).not_to have_received(:send_message)
  end

  it 'closes the free window when the configured recipient changes' do
    resource.update!(external_last_incoming_at: 1.hour.ago)
    resource.update!(phone_number: '+593991111111')
    expect(resource.reload.external_last_incoming_at).to be_nil
  end

  it 'does not resend a notice whose provider result is uncertain' do
    resource.update!(external_last_incoming_at: 1.hour.ago)
    notice.inbox.channel = channel
    allow(channel).to receive(:provider_service).and_return(provider)
    allow(provider).to receive(:send_message).and_raise(Net::ReadTimeout)
    expect { described_class.new(notice).perform }.to raise_error(Net::ReadTimeout)
    described_class.new(notice).perform
    expect(notice.reload.status).to eq('uncertain')
    expect(provider).to have_received(:send_message).once
  end

  it 'does not send a queued booking notice after the appointment has ended' do
    queued = notice
    travel_to(Time.iso8601('2030-01-16T12:00:00-05:00'))
    described_class.new(queued).perform
    expect(queued.reload.status).to eq('skipped')
    expect(provider).not_to have_received(:send_message)
    expect(provider).not_to have_received(:send_template)
  end

  it 'requires the exact recipient on the same WhatsApp inbox' do
    reply[:from] = '593998888888'
    expect(Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: reply).perform).to be(true)
    expect(notice.reload.answer).to be_nil
    expect(resource.reload.external_last_incoming_at).to be_nil
  end

  it 'accepts a decline once, tells the team and leaves the customer appointment booked' do
    message = reply
    2.times { Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: message).perform }
    expect(notice.reload.answer).to eq('decline')
    expect(event.reload.discarded?).to be(false)
    expect(conversation.messages.where(private: true).count).to eq(1)
    expect(conversation.messages.where(private: true).last.content).to include('Ofrece otra persona u hora')
  end

  it 'does not apply an old reply after an A to B to A move' do
    old_reply = reply
    first = event.start_at
    last = event.end_at
    event.update!(start_at: first + 2.hours, end_at: last + 2.hours)
    event.update!(start_at: first, end_at: last)
    Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: old_reply).perform
    expect(notice.reload.answer).to be_nil
    expect(conversation.messages.where(private: true)).to be_empty
  end

  it 'alerts administrators once without opening a chat when the appointment has no conversation' do
    event.update!(conversation: nil)
    message = reply
    expect do
      2.times { Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: message).perform }
    end.to have_enqueued_mail(AdministratorNotifications::CalendarNotificationMailer, :external_declined).once
    expect(event.reload.conversation_id).to be_nil
    expect(event.discarded?).to be(false)
  end

  it 'does not answer the latest appointment when the reply lacks exact context' do
    message = reply.except(:interactive).merge(type: 'text', text: { body: 'No puedo' })
    Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: message).perform
    expect(notice.reload.answer).to be_nil
  end

  it 'leaves a message to the normal path after notices are switched off' do
    message = reply.except(:interactive).merge(type: 'text', text: { body: 'agenda' })
    resource.update!(external_notices_enabled: false)
    expect(Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: message).perform).to be(false)
    expect(notice.reload.answer).to be_nil
  end

  it 'notifies the assigned team member using the existing private note mention path' do
    agent = create(:user, account: account, role: :agent)
    create(:inbox_member, user: agent, inbox: conversation.inbox)
    conversation.update!(assignee: agent)
    Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: reply).perform
    note = conversation.messages.where(private: true).last
    expect(note.content).to include("mention://user/#{agent.id}/")
    Messages::MentionService.new(message: note).perform
    expect(agent.notifications.exists?(secondary_actor: note)).to be(true)
  end

  it 'intercepts a full WhatsApp webhook before creating a customer contact or conversation' do
    message = reply
    counts = [Contact.count, Conversation.count]
    params = { object: 'whatsapp_business_account', entry: [{ changes: [{ value: {
      contacts: [{ wa_id: message[:from], profile: { name: 'Ana' } }], messages: [message]
    } }] }] }.with_indifferent_access
    Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: channel.inbox, params: params).perform
    expect([Contact.count, Conversation.count]).to eq(counts)
    expect(notice.reload.answer).to eq('decline')
  end

  it 'opens the window at the actual incoming timestamp rather than webhook retry time' do
    message = reply.merge(timestamp: 2.days.ago.to_i.to_s)
    Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: message).perform
    expect(resource.reload.external_last_incoming_at).to eq(2.days.ago)
  end

  it 'uses the upstream webhook deduplication when an older answer is retried after a newer one' do
    first = reply.deep_dup
    first[:id] = "wamid.#{SecureRandom.uuid}"
    first[:interactive][:button_reply][:id] = "calendar-external:#{notice.reply_token}:accept"
    [first, reply, first].each do |message|
      params = { entry: [{ changes: [{ value: { messages: [message] } }] }] }.with_indifferent_access
      Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: channel.inbox, params: params).perform
    end
    expect(notice.reload.answer).to eq('decline')
    expect(conversation.messages.where(private: true).count).to eq(1)
  end

  it 'captures reschedule and cancellation and suppresses an obsolete outgoing notice' do
    first = notice
    event.update!(start_at: event.start_at + 1.hour, end_at: event.end_at + 1.hour)
    expect(resource.external_notices.order(:id).last.kind).to eq('reschedule')
    expect(first.current?).to be(false)
    event.update!(appointment_status: 'cancelled', deleted_at: Time.current)
    expect(resource.external_notices.order(:id).last.kind).to eq('cancellation')
  end

  it 'shows only this external persons agenda in the account timezone' do
    travel_to(Time.iso8601('2030-01-15T07:00:00-05:00'))
    event
    other = account.calendar_resources.create!(name: 'Other', kind: 'external', calendar_connection_calendar: calendar)
    account.calendar_events.create!(calendar_connection: connection, external_calendar_id: 'doctor', google_event_id: 'secret',
                                    summary: 'PRIVATE', start_at: event.start_at, end_at: event.end_at, calendar_resource: other)
    result = Calendar::ExternalNotices::Scheduler.agenda(resource, key: 'requested', requested: true)
    expect(result.snapshot['body']).to include('10:00', 'America/Guayaquil', 'Consulta')
    expect(result.snapshot['body']).not_to include('PRIVATE')
  end

  it 'deduplicates the daily schedule across repeated scheduler runs' do
    resource.update!(external_daily_agenda: true)
    event
    travel_to(Time.iso8601('2030-01-15T07:05:00-05:00'))
    2.times { Calendar::ExternalAgendasJob.perform_now }
    expect(resource.external_notices.where(kind: 'daily').count).to eq(1)
  end

  it 'prepares utility drafts without submitting anything to Meta' do
    definitions = Calendar::ExternalNotices::Templates::NAMES.keys.map { |kind| Calendar::ExternalNotices::Templates.definition(kind, account) }
    expect(definitions.size).to eq(3)
    expect(definitions.pluck(:category).uniq).to eq(['UTILITY'])
    expect(WebMock).not_to have_requested(:post, /graph.facebook.com/)
  end

  it 'uses English for external notices and their exact reply actions' do
    account.update!(locale: 'en')
    message = reply
    expect(notice.snapshot.fetch('body')).to start_with('Hi Ana')
    expect(notice.snapshot.fetch('items').pluck('title')).to eq(['I can attend', 'I cannot attend'])
    Calendar::ExternalNotices::Incoming.new(inbox: channel.inbox, message: message).perform
    expect(conversation.messages.where(private: true).last.content).to include('Offer another person or time')
  end

  it 'rejects a foreign inbox at the settings boundary' do
    foreign_channel = create(:channel_whatsapp, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    resource.external_inbox = foreign_channel.inbox
    expect(resource).not_to be_valid
  end

  it 'turns notices off when their WhatsApp inbox is deleted' do
    stub_request(:post, %r{graph.facebook.com/v[0-9.]+/[0-9]+(?:/deregister)?$})
      .to_return(status: 200, body: '{}', headers: { 'Content-Type' => 'application/json' })
    stub_request(:delete, %r{graph.facebook.com/v[0-9.]+/[0-9]+/subscribed_apps$})
      .to_return(status: 200, body: '{}', headers: { 'Content-Type' => 'application/json' })
    channel.inbox.destroy!
    expect(resource.reload).to have_attributes(external_notices_enabled: false, external_paid_templates: false, external_inbox_id: nil)
  end

  describe 'when the calendar function is not active' do
    it 'prepares nothing while the account has no Calendars feature' do
      account.disable_features!('calendar_integration')
      expect { event }.not_to change(CalendarExternalNotice, :count)
    end

    it 'prepares nothing while the calendar is paused' do
      calendar.update!(is_enabled: false)
      expect { event }.not_to change(CalendarExternalNotice, :count)
    end

    it 'skips a pending notice if the feature is switched off before sending' do
      pending_notice = notice
      account.disable_features!('calendar_integration')
      described_class.new(pending_notice).perform
      expect(pending_notice.reload.status).to eq('skipped')
      expect(provider).not_to have_received(:send_message)
    end
  end
end

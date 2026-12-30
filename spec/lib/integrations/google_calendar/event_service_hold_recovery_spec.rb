require 'rails_helper'

RSpec.describe Integrations::GoogleCalendar::EventService do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  let!(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let!(:user) { create(:user, account: account, role: :administrator) }
  let!(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let(:person) { account.calendar_resources.create!(name: 'Doctor', kind: 'external', calendar_connection_calendar: calendar) }
  let(:engine) { described_class.new(account: account, user: user, connection: connection) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:start_at) { Time.iso8601('2030-01-15T10:00:00-05:00') }
  let(:params) { { calendar_id: 'doctor', start: start_at.iso8601, end: (start_at + 30.minutes).iso8601, idempotency_key: 'attempt' } }
  let(:remote) do
    { 'id' => CalendarBookingHold.sole.google_event_id, 'summary' => 'Visit',
      'start' => { 'dateTime' => start_at.iso8601 }, 'end' => { 'dateTime' => (start_at + 30.minutes).iso8601 } }
  end

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    person
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_events).and_return([])
    allow(client).to receive(:create_event).and_raise(Net::ReadTimeout)
    allow(client).to receive(:anonymize_event) { |**attributes| remote.merge('summary' => attributes.fetch(:summary), 'description' => '') }
  end

  it 'R3-01 abandons a missing remote event after its actor leaves the account' do
    expect { engine.create(params) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    hold.update!(expires_at: 1.second.ago)
    account.account_users.find_by!(user: user).destroy!
    allow(client).to receive(:get_event).and_raise(Integrations::GoogleCalendar::Client::Error.new('missing', code: 404))
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(hold.reload).to be_abandoned
    expect(CalendarBookingHold.overlapping(account_id: account.id, calendar_ids: ['doctor'], first: start_at,
                                           last: start_at + 30.minutes)).to be_empty
  end

  it 'R3-01 finalizes an existing remote event after its actor leaves the account' do
    expect { engine.create(params) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    response = remote
    hold.update!(expires_at: 1.second.ago)
    account.account_users.find_by!(user: user).destroy!
    allow(client).to receive(:get_event).and_return(response)
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(CalendarBookingHold.exists?(hold.id)).to be(false)
    expect(account.calendar_events.sole.google_event_id).to eq(response.fetch('id'))
  end

  it 'R3-01 finishes the accepted conversation booking after its actor loses membership' do
    conversation = create(:conversation, account: account)
    attributes = params.merge(contact_id: conversation.contact_id, conversation_id: conversation.display_id, send_to_contact: true)
    expect { engine.create(attributes) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    response = remote
    hold.update!(expires_at: 1.second.ago)
    account.account_users.find_by!(user: user).destroy!
    allow(client).to receive(:get_event).and_return(response)
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(CalendarBookingHold.exists?(hold.id)).to be(false)
    expect(account.calendar_events.sole).to have_attributes(contact_id: conversation.contact_id, conversation_id: conversation.id)
    expect(conversation.messages.outgoing.count).to eq(1)
  end

  it 'R3-01 finishes the accepted conversation booking after its actor becomes a limited agent' do
    conversation = create(:conversation, account: account)
    attributes = params.merge(contact_id: conversation.contact_id, conversation_id: conversation.display_id, send_to_contact: true)
    expect { engine.create(attributes) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    response = remote
    hold.update!(expires_at: 1.second.ago)
    account.account_users.find_by!(user: user).update!(role: :agent)
    account.update!(settings: account.settings.merge('agent_contact_visibility' => 'inbox'))
    allow(client).to receive(:get_event).and_return(response)
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(CalendarBookingHold.exists?(hold.id)).to be(false)
    expect(account.calendar_events.sole).to have_attributes(contact_id: conversation.contact_id, conversation_id: conversation.id)
  end

  it 'R3-01 completes a pending notice once after its actor leaves the account' do
    conversation = create(:conversation, account: account)
    attributes = params.merge(contact_id: conversation.contact_id, conversation_id: conversation.display_id, send_to_contact: true)
    expect { engine.create(attributes) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    allow(client).to receive(:get_event).and_return(remote)
    allow(engine).to receive(:finish_persisted_booking!).and_raise('worker stopped')
    expect { engine.reconcile_booking_hold!(hold) }.to raise_error('worker stopped')
    hold.update!(expires_at: 1.second.ago)
    account.account_users.find_by!(user: user).destroy!
    2.times { Calendar::ReconcileBookingHoldJob.perform_now(hold.id) }
    expect(conversation.messages.outgoing.count).to eq(1)
    expect(CalendarBookingHold.exists?(hold.id)).to be(false)
  end

  %w[inactive_connection disabled_calendar removed_calendar inactive_person removed_person inactive_service removed_service].each do |change|
    it "R3-01 closes an accepted booking after #{change}" do
      service = account.calendar_services.create!(name: 'Visit', duration_minutes: 30)
      service.calendar_service_resources.create!(account: account, calendar_resource: person)
      attributes = params.except(:calendar_id, :end).merge(calendar_service_id: service.id, calendar_resource_id: person.id)
      expect { Calendar::ServiceBooking.new(account: account, user: user).create(attributes) }.to raise_error(Net::ReadTimeout)
      hold = CalendarBookingHold.sole
      response = remote
      hold.update!(expires_at: 1.second.ago)
      connection.update!(is_active: false) if change == 'inactive_connection'
      calendar.update!(is_enabled: false) if change == 'disabled_calendar'
      if change == 'removed_calendar'
        person.destroy!
        calendar.destroy!
      end
      person.update!(active: false) if change == 'inactive_person'
      person.destroy! if change == 'removed_person'
      service.update!(active: false) if change == 'inactive_service'
      service.destroy! if change == 'removed_service'
      allow(client).to receive(:get_event).and_return(response)
      Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
      expect(CalendarBookingHold.exists?(hold.id)).to be(false)
      expect(account.calendar_events.sole.google_event_id).to eq(response.fetch('id'))
    end
  end

  it 'R2-01 protects a classic booking through a second connection to the resource calendar' do
    other = create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now)
    other.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true)
    allow(client).to receive(:create_event) do
      expect(CalendarBookingHold.count).to eq(1)
      raise Net::ReadTimeout
    end
    expect { described_class.new(account: account, user: user, connection: other).create(params) }.to raise_error(Net::ReadTimeout)
  end

  it 'R2-02 rejects the late writer after a 404 abandoned its claim and deletes only its preassigned remote ID' do
    late_id = nil
    allow(client).to receive(:get_event).and_raise(Integrations::GoogleCalendar::Client::Error.new('missing', code: 404))
    allow(client).to receive(:delete_event)
    allow(client).to receive(:create_event) do |**attributes|
      hold = CalendarBookingHold.sole
      late_id = attributes.fetch(:event_id)
      hold.update!(expires_at: 1.second.ago)
      key = format(Redis::RedisKeys::CALENDAR_BOOKING_LOCK, account_id: account.id, calendar_id: 'doctor')
      Redis::Alfred.with { |redis| redis.del(key) }
      Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
      { 'id' => late_id, 'summary' => 'Late',
        'start' => { 'dateTime' => start_at.iso8601 }, 'end' => { 'dateTime' => (start_at + 30.minutes).iso8601 } }
    end
    expect { engine.create(params) }.to raise_error(described_class::SlotBusy)
    expect(account.calendar_events.count).to eq(0)
    expect(CalendarBookingHold.sole.state).to eq('abandoned')
    expect(client).to have_received(:delete_event).with(calendar_id: 'doctor', event_id: late_id, send_updates: 'none')
  end

  it 'R2-03 closes an uncertain booking after its contact was deleted, without retaining personal text' do
    contact = create(:contact, account: account, name: 'Deleted Person')
    expect { engine.create(params.merge(contact_id: contact.id, description: 'Deleted Person private')) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    response = remote
    contact.destroy!
    hold.update!(expires_at: 1.second.ago)
    allow(client).to receive(:get_event).and_return(response)
    allow(client).to receive(:anonymize_event) do |**attributes|
      expect(ActiveRecord::Base.connection.transaction_open?).to be(false)
      response.merge('summary' => attributes.fetch(:summary), 'description' => '')
    end
    allow(client).to receive(:delete_event)
    allow(ChatwootExceptionTracker).to receive(:new).and_return(instance_double(ChatwootExceptionTracker, capture_exception: true))
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(CalendarBookingHold.exists?(hold.id)).to be(false)
    record = account.calendar_events.sole
    expect([record.contact_id, record.invitation_text]).to eq([nil, nil])
    expect(record.summary).not_to include('Deleted Person')
    expect(client).to have_received(:anonymize_event).with(calendar_id: 'doctor', event_id: response.fetch('id'), summary: record.summary)
  end

  it 'R2-04 hides the provisional when another connection reads the same remote calendar' do
    expect { engine.create(params) }.to raise_error(Net::ReadTimeout)
    other = create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now)
    other.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true)
    allow(client).to receive(:list_events).and_return([remote.merge('description' => 'Private contact data')])
    reader = described_class.new(account: account, user: user, connection: other)
    expect(reader.list(calendar_id: 'doctor', time_min: start_at.iso8601, time_max: (start_at + 1.hour).iso8601)).to be_empty
  end

  it 'R2-05 retries the persisted pending notice once after losing Redis following the Google response' do
    conversation = create(:conversation, account: account)
    attributes = params.merge(contact_id: conversation.contact_id, conversation_id: conversation.display_id, send_to_contact: true)
    allow(client).to receive(:create_event) do
      response = remote
      key = format(Redis::RedisKeys::CALENDAR_BOOKING_LOCK, account_id: account.id, calendar_id: 'doctor')
      Redis::Alfred.with { |redis| redis.del(key) }
      response
    end
    expect { engine.create(attributes) }.to raise_error(described_class::SlotBusy)
    record = account.calendar_events.sole
    expect(conversation.messages.outgoing.count).to eq(0)
    allow(client).to receive(:get_event).and_return(
      { 'id' => record.google_event_id, 'summary' => record.summary,
        'start' => { 'dateTime' => record.start_at.iso8601 }, 'end' => { 'dateTime' => record.end_at.iso8601 } }
    )
    2.times { described_class.new(account: account, user: user, connection: connection).create(attributes) }
    expect([conversation.messages.outgoing.count, CalendarBookingHold.count]).to eq([1, 0])
    expect(client).to have_received(:create_event).once
  end

  it 'R2-02 revisits a nonoccupying abandoned ID for 24 hours if its writer died before cleaning up' do
    expect { engine.create(params) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    response = remote
    hold.update!(expires_at: 1.second.ago)
    allow(client).to receive(:get_event).and_raise(Integrations::GoogleCalendar::Client::Error.new('missing', code: 404))
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(hold.reload).to be_abandoned
    expect(CalendarBookingHold.overlapping(account_id: account.id, calendar_ids: ['doctor'], first: start_at,
                                           last: start_at + 30.minutes)).to be_empty
    allow(client).to receive(:get_event).and_return(response)
    allow(client).to receive(:delete_event) { expect(ActiveRecord::Base.connection.transaction_open?).to be(false) }
    hold.update!(expires_at: 1.second.ago)
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(hold.reload).to be_abandoned
    travel 24.hours
    connection.update!(access_token_expires_at: 2.hours.from_now)
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(CalendarBookingHold.exists?(hold.id)).to be(false)
    expect(client).to have_received(:delete_event).with(calendar_id: 'doctor', event_id: response.fetch('id'), send_updates: 'none').twice
  end

  it 'R2-03 retains and sanitizes a creation whose conversation was removed during the Google request' do
    conversation = create(:conversation, account: account)
    allow(client).to receive(:delete_event)
    allow(client).to receive(:create_event) do
      response = remote
      conversation.destroy!
      response
    end
    attributes = params.merge(contact_id: conversation.contact_id, conversation_id: conversation.display_id, description: 'Private details')
    engine.create(attributes)
    expect(CalendarBookingHold.count).to eq(0)
    expect(account.calendar_events.sole).to have_attributes(conversation_id: nil, invitation_text: nil)
    expect(client).not_to have_received(:delete_event)
    expect(client).to have_received(:anonymize_event).once
  end

  it 'R2-03 closes a recovered booking whose service was deleted rather than retrying its old references forever' do
    service = account.calendar_services.create!(name: 'Visit', duration_minutes: 30)
    service.calendar_service_resources.create!(account: account, calendar_resource: person)
    attributes = params.except(:calendar_id, :end).merge(calendar_service_id: service.id, calendar_resource_id: person.id)
    expect { Calendar::ServiceBooking.new(account: account, user: user).create(attributes) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    response = remote
    service.destroy!
    hold.update!(expires_at: 1.second.ago)
    allow(client).to receive(:get_event).and_return(response)
    allow(client).to receive(:delete_event)
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(CalendarBookingHold.count).to eq(0)
    expect(account.calendar_events.sole).to have_attributes(calendar_service_id: nil, calendar_resource_id: person.id)
    expect(client).to have_received(:anonymize_event).once
    expect(client).not_to have_received(:delete_event)
  end

  it 'R2-03 increases remote retry waits while preserving an uncertain occupation' do
    expect { engine.create(params) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    allow(client).to receive(:get_event).and_raise(Net::ReadTimeout)
    allow(ChatwootExceptionTracker).to receive(:new).and_return(instance_double(ChatwootExceptionTracker, capture_exception: true))
    [5.minutes, 10.minutes, 20.minutes].each do |delay|
      hold.update!(expires_at: 1.second.ago)
      Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
      expect(hold.reload.expires_at).to eq(Time.current + delay)
      expect(hold).to be_pending
    end
  end

  it 'R2-03 removes personal data from the pending hold even when its remote cleanup must retry' do
    contact = create(:contact, account: account)
    expect { engine.create(params.merge(contact_id: contact.id, description: 'Deleted personal text')) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    response = remote
    contact.destroy!
    hold.update!(expires_at: 1.second.ago)
    allow(client).to receive(:get_event).and_return(response)
    allow(client).to receive(:anonymize_event).and_raise(Net::ReadTimeout)
    allow(ChatwootExceptionTracker).to receive(:new).and_return(instance_double(ChatwootExceptionTracker, capture_exception: true))
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect(hold.reload).to be_pending
    expect(hold.data.fetch('params')).to include('contact_id' => nil, 'description' => nil)
    expect(hold.data.to_json).not_to include('Deleted personal text')
    expect(hold.data['repair_references']).to be(true)
    allow(client).to receive(:anonymize_event).and_return(response.merge('summary' => 'Appointment', 'description' => ''))
    hold.update!(expires_at: 1.second.ago)
    Calendar::ReconcileBookingHoldJob.perform_now(hold.id)
    expect([CalendarBookingHold.count, account.calendar_events.sole.contact_id]).to eq([0, nil])
  end

  it 'R2-04 hides an abandoned remote creation from a second connection' do
    expect { engine.create(params) }.to raise_error(Net::ReadTimeout)
    response = remote
    CalendarBookingHold.sole.abandon!
    other = create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now)
    other.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true)
    allow(client).to receive(:list_events).and_return([response])
    reader = described_class.new(account: account, user: user, connection: other)
    expect(reader.list(calendar_id: 'doctor', time_min: start_at.iso8601, time_max: (start_at + 1.hour).iso8601)).to be_empty
  end

  it 'R2-05 commits the local notice and completion together, including a rollback after creating the message' do
    conversation = create(:conversation, account: account)
    attributes = params.merge(contact_id: conversation.contact_id, conversation_id: conversation.display_id, send_to_contact: true)
    expect { engine.create(attributes) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    allow(client).to receive(:get_event).and_return(remote)
    allow(engine).to receive(:notify_contact_or_bot!).and_wrap_original do |original, *arguments|
      original.call(*arguments)
      raise 'failure after notice insertion'
    end
    expect { engine.reconcile_booking_hold!(hold) }.to raise_error('failure after notice insertion')
    expect(hold.reload).to be_finalizing
    expect(conversation.messages.outgoing.count).to eq(0)
    expect(CalendarBookingHold.overlapping(account_id: account.id, calendar_ids: ['doctor'], first: start_at,
                                           last: start_at + 30.minutes)).to be_empty
    expect(hold.data.fetch('finalization').fetch('occurrence')).to eq(Calendar::NoticeOccurrence.snapshot(account.calendar_events.sole))
    allow(engine).to receive(:notify_contact_or_bot!).and_call_original
    2.times { engine.reconcile_booking_hold!(hold) }
    expect([conversation.messages.outgoing.count, CalendarBookingHold.count]).to eq([1, 0])
  end

  %w[cancelled past moved remotely_moved remotely_past].each do |obsolete|
    it "R2-05 skips a pending notice if the appointment was #{obsolete}" do
      conversation = create(:conversation, account: account)
      attributes = params.merge(contact_id: conversation.contact_id, conversation_id: conversation.display_id, send_to_contact: true)
      expect { engine.create(attributes) }.to raise_error(Net::ReadTimeout)
      hold = CalendarBookingHold.sole
      response = remote
      allow(client).to receive(:get_event).and_return(response)
      allow(engine).to receive(:finish_persisted_booking!).and_raise('worker died after persisting the appointment')
      expect { engine.reconcile_booking_hold!(hold) }.to raise_error('worker died after persisting the appointment')
      record = account.calendar_events.sole
      record.update!(appointment_status: 'cancelled') if obsolete == 'cancelled'
      record.update!(start_at: start_at + 1.hour, end_at: start_at + 90.minutes) if obsolete == 'moved'
      if obsolete.start_with?('remotely_')
        remote_start = obsolete == 'remotely_past' ? 1.hour.ago : start_at + 1.hour
        response['start'] = { 'dateTime' => remote_start.iso8601 }
        response['end'] = { 'dateTime' => (remote_start + 30.minutes).iso8601 }
      end
      if obsolete == 'past'
        travel_to(start_at + 1.hour)
        connection.update!(access_token_expires_at: 2.hours.from_now)
      end
      hold.update!(expires_at: 1.second.ago)
      2.times { Calendar::ReconcileBookingHoldJob.perform_now(hold.id) }
      expect(conversation.messages.outgoing.count).to eq(0)
      expect(CalendarBookingHold.count).to eq(0)
    end
  end

  it 'R2-02 cleans its own late POST even if its tombstone has already been purged' do
    allow(client).to receive(:delete_event)
    allow(client).to receive(:create_event) do
      response = remote
      CalendarBookingHold.sole.destroy!
      response
    end
    expect { engine.create(params) }.to raise_error(described_class::SlotBusy)
    expect(account.calendar_events.count).to eq(0)
    expect(client).to have_received(:delete_event).once
  end

  it 'R2-02 retains an abandoned tombstone if the original writer fails before its POST' do
    expect { engine.create(params) }.to raise_error(Net::ReadTimeout)
    hold = CalendarBookingHold.sole
    hold.abandon!
    resumed = described_class.new(account: account, user: user, connection: connection)
    allow(resumed).to receive(:assert_booking_lock!).and_raise(Integrations::GoogleCalendar::BookingLock::Lost)
    writer = Integrations::GoogleCalendar::BookingHold.new(resumed)
    expect { writer.write(hold) { raise 'must not POST' } }.to raise_error(Integrations::GoogleCalendar::BookingLock::Lost)
    expect(hold.reload).to be_abandoned
  end

  context 'with an approved WhatsApp reschedule template' do
    let(:channel) do
      definition = Calendar::TemplateDefinitions.definition(:reschedule, 'es')
      templates = [{ 'id' => 'changed-es', 'name' => 'cita_cambio', 'language' => 'es', 'status' => 'APPROVED', 'category' => 'UTILITY',
                     'parameter_format' => 'NAMED',
                     'components' => [{ 'type' => 'BODY', 'text' => definition[:body] },
                                      { 'type' => 'BUTTONS', 'buttons' => definition[:buttons].map do |text|
                                        { 'type' => 'QUICK_REPLY', 'text' => text }
                                      end }] }]
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false,
                                provider_config: { 'business_account_id' => 'local-waba' }, message_templates: templates)
    end
    let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }

    before do
      account.update!(locale: 'es')
      Calendar::TemplateResources.new(account: account, function: 'reschedule', language: 'es', channel: channel)
                                 .link!(template_name: 'cita_cambio', remote_template_id: 'changed-es')
      create(:message, conversation: conversation, message_type: :incoming, created_at: 3.days.ago)
    end

    %w[retry collector].each do |recovery|
      it "R2-05 completes cita_cambio exactly once through #{recovery} after a move lost Redis" do
        attributes = params.merge(contact_id: conversation.contact_id, conversation_id: conversation.display_id, send_whatsapp_template: false)
        allow(client).to receive(:create_event) { remote }
        result = engine.create(attributes)
        allow(client).to receive(:get_event).and_return(
          { 'id' => result[:id], 'start' => { 'dateTime' => start_at.iso8601 },
            'end' => { 'dateTime' => (start_at + 30.minutes).iso8601 }, 'attendees' => [] }
        )
        moved = start_at + 1.hour
        response = { 'id' => result[:id], 'summary' => 'Visit',
                     'start' => { 'dateTime' => moved.iso8601 }, 'end' => { 'dateTime' => (moved + 30.minutes).iso8601 } }
        allow(client).to receive(:update_event) do
          key = format(Redis::RedisKeys::CALENDAR_BOOKING_LOCK, account_id: account.id, calendar_id: 'doctor')
          Redis::Alfred.with { |redis| redis.del(key) }
          response
        end
        move_params = attributes.merge(start: moved.iso8601, end: (moved + 30.minutes).iso8601, send_whatsapp_template: true)
        expect { engine.update(result[:id], move_params) }.to raise_error(described_class::SlotBusy)
        hold = CalendarBookingHold.sole
        expect(hold.data.fetch('finalization').fetch('event_name')).to eq('rescheduled')
        allow(client).to receive(:get_event).and_return(response)
        engine.update(result[:id], move_params) if recovery == 'retry'
        hold.update!(expires_at: 1.second.ago) if CalendarBookingHold.exists?(hold.id)
        2.times { Calendar::ReconcileBookingHoldJob.perform_now(hold.id) }
        message = conversation.messages.outgoing.sole
        expect(message.additional_attributes.dig('template_params', 'name')).to eq('cita_cambio')
        expect(Calendar::NoticeOccurrence.current?(message, account.calendar_events.sole)).to be(true)
        expect(CalendarBookingHold.count).to eq(0)
        expect(client).to have_received(:update_event).once
      end
    end
  end
end

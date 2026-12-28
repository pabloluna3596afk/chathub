require 'rails_helper'

RSpec.describe Integrations::GoogleCalendar::EventService do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, email: 'customer@example.test') }
  let(:connection) do
    create(:calendar_connection, account: account, connected_by: admin, access_token: 'local', access_token_expires_at: 1.hour.from_now)
  end
  let(:client) { Integrations::GoogleCalendar::Client.new('local') }
  let(:attendees) { [] }
  let(:record) do
    connection.calendar_events.create!(account: account, external_calendar_id: 'main', google_event_id: 'consent-event', contact: contact,
                                       summary: 'Visit', start_at: '2030-01-15T15:00:00Z', end_at: '2030-01-15T15:30:00Z')
  end
  let(:remote) do
    { 'id' => record.google_event_id, 'etag' => '"one"', 'summary' => record.summary, 'start' => { 'dateTime' => record.start_at.iso8601 },
      'end' => { 'dateTime' => record.end_at.iso8601 }, 'attendees' => attendees }
  end
  let(:writes) { [] }
  let(:params) do
    { calendar_id: 'main', contact_id: contact.id, attendee_email: contact.email, start: '2030-01-15T16:00:00Z', end: '2030-01-15T16:30:00Z',
      summary: 'Moved', etag: '"one"' }
  end

  before do
    calendar = connection.connection_calendars.create!(account: account, external_id: 'main', is_enabled: true)
    account.calendar_resources.create!(name: 'Attendant', kind: 'external', calendar_connection_calendar: calendar)
    client
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_events).and_return([])
    allow(client).to receive(:get_event).and_return(remote)
    allow(client).to receive(:patch) do |_path, body, query, *_headers|
      writes << { body: body, query: query }
      remote.merge(body.deep_stringify_keys)
    end
  end

  after do
    Redis::Alfred.delete(format(Redis::RedisKeys::CALENDAR_EVENT_LOCK, account_id: account.id, event_id: record.google_event_id))
  end

  it 'reads the actual guests of a Google event that has not been imported locally' do
    allow(client).to receive(:get_event).and_return({ 'attendees' => [
                                                      { 'email' => 'organizer@example.test', 'organizer' => true },
                                                      { 'email' => 'room@example.test', 'resource' => true },
                                                      { 'email' => 'guest@example.test' }
                                                    ] })
    result = described_class.new(account: account, user: admin, connection: connection)
                            .invitation_context(event_id: 'remote-only', calendar_id: 'main')
    expect(result).to eq(emails: ['guest@example.test'])
  end

  [User, AgentBot].each do |actor_class|
    context actor_class.name do
      let(:actor) { actor_class == User ? admin : create(:agent_bot, account: account) }

      it 'R4-02 never adds or notifies a contact when moving an event without Google attendees' do
        described_class.new(account: account, user: actor, connection: connection).update(record.google_event_id, params)
        expect(writes.sole[:body]).not_to have_key(:attendees)
        expect(writes.sole[:query]).not_to include(sendUpdates: 'all')
      end

      it 'R4-02 recovers an accepted move without introducing an invitation or writing twice' do
        engine = described_class.new(account: account, user: actor, connection: connection)
        allow(client).to receive(:patch) do |_path, body, query, *_headers|
          writes << { body: body, query: query }
          remote.merge!(body.deep_stringify_keys)
          Redis::Alfred.delete(format(Redis::RedisKeys::CALENDAR_BOOKING_LOCK, account_id: account.id, calendar_id: 'main'))
          remote
        end
        expect { engine.update(record.google_event_id, params) }.to raise_error(described_class::SlotBusy)
        hold = CalendarBookingHold.sole
        2.times { engine.reconcile_booking_hold!(hold) if CalendarBookingHold.exists?(hold.id) }
        expect(writes.size).to eq(1)
        expect(writes.sole[:body]).not_to have_key(:attendees)
        expect(writes.sole[:query]).to include(sendUpdates: 'none')
        expect(record.reload.start_at).to eq(Time.iso8601(params[:start]))
        expect(CalendarBookingHold.count).to eq(0)
      end

      context 'with existing Google guests different from the contact email' do
        let(:attendees) { [{ 'email' => 'invited@example.test', 'responseStatus' => 'accepted' }] }

        it 'R4-02 preserves the Google guest list and notifies it without replacing recipients' do
          described_class.new(account: account, user: actor, connection: connection).update(record.google_event_id, params)
          expect(writes.sole[:body]).not_to have_key(:attendees)
          expect(writes.sole[:query]).to include(sendUpdates: 'all')
        end
      end

      it 'R4-02 adds an invitation only with explicit consent' do
        described_class.new(account: account, user: actor, connection: connection).update(record.google_event_id,
                                                                                          params.merge(send_google_invitation: true))
        expect(writes.sole[:body][:attendees]).to eq([{ email: contact.email }])
        expect(writes.sole[:query]).to include(sendUpdates: 'all')
      end
    end
  end
end

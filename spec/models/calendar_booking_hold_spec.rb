require 'rails_helper'

RSpec.describe CalendarBookingHold do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  let(:account) { create(:account) }
  let(:connection) { create(:calendar_connection, account: account) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'person', is_enabled: true) }
  let!(:room) { connection.connection_calendars.create!(account: account, external_id: 'room', is_enabled: true) }
  let(:attributes) do
    { account: account, calendar_connection: connection, calendar_ids: [calendar.external_id, room.external_id], external_calendar_id: 'person',
      google_event_id: 'first', start_at: 1.day.from_now, end_at: 1.day.from_now + 30.minutes, data: {} }
  end

  it 'atomically admits one provisional when Redis is unavailable and two database writers race' do
    ready = Queue.new
    start = Queue.new
    attempts = Array.new(2) do |index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          start.pop
          described_class.reserve!(attributes.merge(google_event_id: index.to_s)) { nil }
          :reserved
        rescue Integrations::GoogleCalendar::EventService::SlotBusy
          :busy
        end
      end
    end
    2.times { ready.pop }
    2.times { start << true }
    expect(attempts.map(&:value).sort).to eq([:busy, :reserved])
    expect([described_class.count, CalendarEvent.count]).to eq([1, 0])
  end

  it 'rejects a foreign connection through validation and the composite database foreign key' do
    foreign = create(:calendar_connection)
    expect(described_class.new(attributes.merge(calendar_connection: foreign, expires_at: 5.minutes.from_now))).not_to be_valid
    hold = described_class.reserve!(attributes) { nil }
    expect do
      ActiveRecord::Base.connection.execute("UPDATE calendar_booking_holds SET calendar_connection_id=#{foreign.id} WHERE id=#{hold.id}")
    end.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it 'rejects an actor belonging only to another account' do
    foreign = create(:user)
    expect(described_class.new(attributes.merge(actor: foreign, expires_at: 5.minutes.from_now))).not_to be_valid
  end

  it 'permits retries after membership revocation but validates an actor reassignment' do
    actor = create(:user, account: account)
    hold = described_class.reserve!(attributes.merge(actor: actor)) { nil }
    account.account_users.find_by!(user: actor).destroy!
    expect { hold.postpone! }.to change { hold.reload.retry_count }.by(1)
    expect { hold.update!(actor: create(:user)) }.to raise_error(ActiveRecord::RecordInvalid)
    hold.reload.abandon!
    expect(hold.reload).to be_abandoned
  end
end

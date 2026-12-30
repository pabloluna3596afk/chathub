require 'rails_helper'

RSpec.describe Integrations::GoogleCalendar::Client do
  it 'batches calendars into a single freeBusy call and excludes individual calendar errors' do
    request = stub_request(:post, 'https://www.googleapis.com/calendar/v3/freeBusy')
              .with(body: { timeMin: '2030-01-15T10:00:00Z', timeMax: '2030-01-15T12:00:00Z', items: [{ id: 'a' }, { id: 'b' }] }.to_json)
              .to_return(status: 200, headers: { 'Content-Type' => 'application/json' },
                         body: { calendars: { a: { busy: [{ start: '2030-01-15T10:30:00Z', end: '2030-01-15T11:00:00Z' }] },
                                              b: { errors: [{ reason: 'notFound' }] } } }.to_json)
    result = described_class.new('local').free_busy(calendar_ids: %w[a b a], time_min: '2030-01-15T10:00:00Z', time_max: '2030-01-15T12:00:00Z')
    expect(result).to eq('a' => [{ 'start' => { 'dateTime' => '2030-01-15T10:30:00Z' }, 'end' => { 'dateTime' => '2030-01-15T11:00:00Z' } }])
    expect(request).to have_been_requested.once
  end
end

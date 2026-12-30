require 'rails_helper'

RSpec.describe Integrations::GoogleCalendar::Client do
  let(:client) { described_class.new('local-token') }
  let(:url) { 'https://www.googleapis.com/calendar/v3/calendars/shared/events/preassigned' }

  it 'cleans a late provisional without notifying attendees' do
    request = stub_request(:delete, url).with(query: { sendUpdates: 'none' }).to_return(status: 204)
    client.delete_event(calendar_id: 'shared', event_id: 'preassigned', send_updates: 'none')
    expect(request).to have_been_requested.once
  end

  it 'removes personal fields while preserving the remote appointment, without notifying attendees' do
    request = stub_request(:patch, url).with(
      query: { sendUpdates: 'none' },
      body: { summary: 'Appointment', description: '', attendees: [],
              extendedProperties: { private: { inboxhub_contact_id: nil, inboxhub_conversation_id: nil } } }.to_json
    ).to_return(status: 200, body: { id: 'preassigned' }.to_json, headers: { 'Content-Type' => 'application/json' })
    client.anonymize_event(calendar_id: 'shared', event_id: 'preassigned', summary: 'Appointment')
    expect(request).to have_been_requested.once
  end
end

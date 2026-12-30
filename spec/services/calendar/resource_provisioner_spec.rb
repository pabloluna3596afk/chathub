require 'rails_helper'

RSpec.describe Calendar::ResourceProvisioner do
  let(:account) { create(:account) }
  let(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 1.hour.from_now) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
  let(:attributes) { { 'name' => 'Doctor', 'kind' => 'external', 'phone_number' => '+593990000001' } }
  let(:request_id) { SecureRandom.uuid }
  let(:service) { described_class.new(account: account, connection: connection, request_id: request_id, attributes: attributes) }
  let(:remote) { { 'id' => 'created-calendar', 'summary' => 'Doctor', 'description' => "chathub:calendar-resource:#{account.id}:#{request_id}" } }

  before do
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_calendars).and_return([])
    allow(client).to receive(:create_calendar).and_return(remote)
  end

  it 'creates one Google calendar, one resource and its service links across retries' do
    appointment = account.calendar_services.create!(name: 'Visit', duration_minutes: 30)
    first = service.perform
    expect(service.perform).to eq(first)
    expect(appointment.calendar_resources).to contain_exactly(first)
    expect(client).to have_received(:create_calendar).once
    expect(first.calendar_connection_calendar).to have_attributes(is_enabled: true, hour_start: 8, hour_end: 18)
    expect(account.reload.settings.fetch('calendar_resource_requests').to_json).not_to include('Doctor', '+593990000001')
  end

  it 'recovers a timed-out insert from its Google marker without a second insert' do
    allow(client).to receive(:create_calendar).and_raise(Net::ReadTimeout)
    expect { service.perform }.to raise_error(Net::ReadTimeout)
    allow(client).to receive(:list_calendars).and_return([remote])
    expect(service.perform.name).to eq('Doctor')
    expect(client).to have_received(:create_calendar).once
  end

  it 'leaves an uncertain insert pending if Google cannot yet confirm it' do
    allow(client).to receive(:create_calendar).and_raise(Net::ReadTimeout)
    expect { service.perform }.to raise_error(Net::ReadTimeout)
    expect { service.perform }.to raise_error(described_class::Pending)
    expect(client).to have_received(:create_calendar).once
    expect(account.calendar_resources).to be_empty
  end

  it 'rejects a reused request with changed attributes' do
    service.perform
    changed = described_class.new(account: account, connection: connection, request_id: request_id, attributes: attributes.merge('name' => 'Other'))
    expect { changed.perform }.to raise_error(ArgumentError)
    expect(client).to have_received(:create_calendar).once
  end

  it 'can retry a catalog failure without retaining a claim for an insert that never started' do
    allow(client).to receive(:list_calendars).and_raise(Net::ReadTimeout)
    expect { service.perform }.to raise_error(Net::ReadTimeout)
    expect(account.reload.settings['calendar_resource_requests']).to be_nil
    allow(client).to receive(:list_calendars).and_return([])
    expect(service.perform.name).to eq('Doctor')
    expect(client).to have_received(:create_calendar).once
  end
end

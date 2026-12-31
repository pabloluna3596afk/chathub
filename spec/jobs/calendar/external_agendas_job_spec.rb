require 'rails_helper'

RSpec.describe Calendar::ExternalAgendasJob do
  let(:account) { create(:account, reporting_timezone: 'America/Guayaquil').tap { |record| record.enable_features!('calendar_integration') } }
  let(:connection) { create(:calendar_connection, account: account) }
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
  end
  let!(:resource) do
    account.calendar_resources.create!(name: 'Ana', kind: 'external', phone_number: '+593991234567', calendar_connection_calendar: calendar,
                                       external_inbox: channel.inbox, external_notices_enabled: true, external_daily_agenda: true,
                                       external_daily_agenda_minute: 465)
  end

  let(:provider) { instance_double(Whatsapp::Providers::WhatsappCloudService, send_message: 'wamid.SENT') }

  def appointment(hour, id)
    connection = account.calendar_connections.first || create(:calendar_connection, account: account)
    start = Time.iso8601("2030-01-15T#{format('%02d', hour)}:00:00-05:00")
    account.calendar_events.create!(calendar_connection: connection, external_calendar_id: 'doctor', google_event_id: id, summary: 'Consulta',
                                    start_at: start, end_at: start + 30.minutes, calendar_resource: resource)
  end

  it 'waits for the configured local time and deduplicates later runs that day' do
    appointment(10, 'g-1')
    travel_to(Time.iso8601('2030-01-15T07:40:00-05:00')) { described_class.perform_now }
    expect(resource.external_notices.where(kind: 'daily')).to be_empty
    travel_to(Time.iso8601('2030-01-15T07:45:00-05:00')) { described_class.perform_now }
    travel_to(Time.iso8601('2030-01-15T12:00:00-05:00')) { described_class.perform_now }
    expect(resource.external_notices.where(kind: 'daily').count).to eq(1)
  end

  it 'does not enqueue a daily notice while its switch is off' do
    resource.update!(external_daily_agenda: false)
    travel_to(Time.iso8601('2030-01-15T12:00:00-05:00')) { described_class.perform_now }
    expect(resource.external_notices).to be_empty
  end

  it 'neither creates nor sends the daily agenda when there are no appointments today' do
    travel_to(Time.iso8601('2030-01-15T12:00:00-05:00')) { described_class.perform_now }
    expect(resource.external_notices).to be_empty
  end

  it 'answers a requested agenda without appointments with a natural text and no dash' do
    allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(provider)
    allow(channel.inbox.channel).to receive(:provider_service).and_return(provider)
    travel_to(Time.iso8601('2030-01-15T12:00:00-05:00')) do
      resource.update!(external_last_incoming_at: 1.hour.ago)
      notice = Calendar::ExternalNotices::Scheduler.agenda(resource, key: 'request:1', requested: true)
      Calendar::ExternalNotices::Delivery.new(notice).perform
      expect(notice.reload.status).to eq('sent')
      expect(notice.outgoing_content).to include('no appointments')
      expect(notice.outgoing_content).not_to include('—')
    end
  end

  it 'regenerates the daily agenda at send time when appointments changed after it was prepared' do
    allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(provider)
    allow(channel.inbox.channel).to receive(:provider_service).and_return(provider)
    appointment(10, 'g-1')
    travel_to(Time.iso8601('2030-01-15T07:45:00-05:00')) do
      resource.update!(external_last_incoming_at: 1.hour.ago)
      described_class.perform_now
      notice = resource.external_notices.find_by!(kind: 'daily')
      appointment(11, 'g-2')
      Calendar::ExternalNotices::Delivery.new(notice).perform
      expect(notice.reload.status).to eq('sent')
      expect(notice.snapshot.dig('values', 'count')).to eq(2)
      described_class.perform_now
      expect(resource.external_notices.where(kind: 'daily').count).to eq(1)
    end
  end

  it 'does not send a daily agenda whose appointments were all cancelled before sending' do
    allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(provider)
    allow(channel.inbox.channel).to receive(:provider_service).and_return(provider)
    event = appointment(10, 'g-1')
    travel_to(Time.iso8601('2030-01-15T07:45:00-05:00')) do
      resource.update!(external_last_incoming_at: 1.hour.ago)
      described_class.perform_now
      notice = resource.external_notices.find_by!(kind: 'daily')
      event.update!(appointment_status: 'cancelled', deleted_at: Time.current)
      Calendar::ExternalNotices::Delivery.new(notice).perform
      expect(notice.reload.status).to eq('skipped')
    end
  end

  it 'marks a notice stuck in sending for over 10 minutes as uncertain without resending' do
    allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(provider)
    allow(channel.inbox.channel).to receive(:provider_service).and_return(provider)
    stuck = resource.external_notices.create!(inbox: channel.inbox, recipient: resource.phone_number, kind: 'agenda',
                                              occurrence_key: 'stuck', reply_token: SecureRandom.uuid, status: 'sending', snapshot: {})
    fresh = resource.external_notices.create!(inbox: channel.inbox, recipient: resource.phone_number, kind: 'agenda',
                                              occurrence_key: 'fresh', reply_token: SecureRandom.uuid, status: 'sending', snapshot: {})
    travel_to(Time.iso8601('2030-01-15T12:00:00-05:00')) do
      stuck.update!(updated_at: 11.minutes.ago)
      fresh.update!(updated_at: 2.minutes.ago)
      described_class.perform_now
    end
    expect(stuck.reload.status).to eq('uncertain')
    expect(fresh.reload.status).to eq('sending')
    expect(provider).not_to have_received(:send_message)
  end
end

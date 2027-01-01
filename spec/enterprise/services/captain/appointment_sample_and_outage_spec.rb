require 'rails_helper'

# Free times that are only a sample say so, an agenda that cannot be read is not "no room", and the short label of a time resolves
# to the option only when exactly one option carries it.
# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
RSpec.describe Captain::Tools::CheckAvailabilityTool, 'samples, outages and short labels' do
  let!(:account) { create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil') }
  let!(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
  let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
  let!(:ana) { account.calendar_resources.create!(name: 'Ana', kind: 'external', calendar_connection_calendar: calendar) }
  let!(:consulta) { account.calendar_services.create!(name: 'Consulta', duration_minutes: 30) }
  let!(:limpieza) { account.calendar_services.create!(name: 'Limpieza', duration_minutes: 30) }
  let!(:assistant) do
    create(:captain_assistant, account: account, config: { 'appointments' => {
             'enabled' => true, 'calendar_connection_id' => connection.id, 'calendar_id' => 'doctor',
             'required_contact_fields' => [], 'reminder_1' => { 'enabled' => false }, 'reminder_2' => { 'enabled' => false }
           } })
  end
  let!(:inbox) { create(:inbox, account: account) }
  let!(:contact) { create(:contact, account: account, name: 'Camila', email: 'camila@example.com') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:context) { Struct.new(:state).new({ conversation: { id: conversation.id } }) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }

  around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    [consulta, limpieza].each { |service| service.calendar_service_resources.create!(account: account, calendar_resource: ana) }
    create(:captain_inbox, captain_assistant: assistant, inbox: inbox)
    allow(Captain::QuickReplies).to receive(:supported?).and_return(true)
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive_messages(free_busy: { 'doctor' => [] }, list_events: [], get_event: { 'attendees' => [] })
  end

  def availability(**args)
    described_class.new(assistant).perform(context, from_date: '2030-01-15', to_date: '2030-01-15', calendar_service_id: consulta.id, **args)
  end

  describe 'a sample of the free times (part of the day without an exact time)' do
    it 'says it is a sample when there are more free times than shown' do
      expect(availability(part_of_day: 'afternoon')).to include('solo una muestra', 'at_time')
    end

    it 'does not say it for an exact time' do
      expect(availability(at_time: '15:00')).not_to include('solo una muestra')
    end
  end

  describe 'an agenda that cannot be read' do
    before { allow(client).to receive(:free_busy).and_raise(Integrations::GoogleCalendar::Client::Error, 'down') }

    it 'says the agenda cannot be consulted, for a list and for an exact time, and offers no time' do
      [availability, availability(at_time: '15:00'), availability(part_of_day: 'afternoon')].each do |answer|
        expect(answer).to include('No se pudo acceder al calendario')
        expect(answer).not_to include('start=')
        expect(answer).not_to include('No hay horarios libres')
      end
    end

    it 'does not propose a time either' do
      answer = Captain::Tools::ProposeAppointmentTool.new(assistant).perform(context, start: '2030-01-15T10:00:00-05:00',
                                                                                      calendar_service_id: consulta.id)

      expect(answer).to include('No se pudo acceder al calendario')
      expect(Captain::QuickReplies.take(conversation)).to be_nil
    end
  end

  describe 'a calendar that answers and is full' do
    it 'still says there is no room' do
      busy = { 'start' => { 'dateTime' => '2030-01-15T00:00:00-05:00' }, 'end' => { 'dateTime' => '2030-01-16T00:00:00-05:00' } }
      allow(client).to receive(:free_busy).and_return('doctor' => [busy])

      expect(availability).to include('No hay horarios libres')
    end
  end

  describe 'the short label of a time' do
    def offered_value(service)
      described_class.new(assistant).perform(context, from_date: '2030-01-15', to_date: '2030-01-15', calendar_service_id: service.id)
      Captain::QuickReplies.take(conversation).first['value']
    end

    it 'resolves to the only option that carries it' do
      value = offered_value(consulta)
      label = value.split(' · ').first(2).join(' · ')

      expect(value).to end_with('Consulta · Ana')
      expect(Captain::QuickReplies.choice(conversation, label)).to include('calendar_service_id' => consulta.id)
    end

    it 'is not guessed when two options (two services at the same time) carry it' do
      label = offered_value(consulta).split(' · ').first(2).join(' · ')
      offered_value(limpieza)

      expect(Captain::QuickReplies.choice(conversation, label)).to be_nil
    end

    it 'still resolves the full value of each option' do
      full = offered_value(consulta)
      offered_value(limpieza)

      expect(Captain::QuickReplies.choice(conversation, full)).to include('calendar_service_id' => consulta.id)
    end
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

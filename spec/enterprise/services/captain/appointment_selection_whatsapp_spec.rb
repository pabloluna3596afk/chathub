require 'rails_helper'

RSpec.describe Captain::AppointmentSelection do
  context 'with a WhatsApp conversation' do
    let!(:account) { create(:account, locale: 'es', reporting_timezone: 'America/Guayaquil') }
    let!(:connection) { create(:calendar_connection, account: account, access_token: 'local', access_token_expires_at: 2.hours.from_now) }
    let!(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'doctor', is_enabled: true) }
    let!(:ana) { account.calendar_resources.create!(name: 'Ana', kind: 'external', calendar_connection_calendar: calendar) }
    let!(:beto) { account.calendar_resources.create!(name: 'Beto', kind: 'team', calendar_connection_calendar: calendar) }
    let!(:channel) do
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    end
    let(:inbox) { channel.inbox }
    let!(:assistant) do
      create(:captain_assistant, account: account, config: { 'appointments' => {
               'enabled' => true, 'calendar_connection_id' => connection.id, 'calendar_id' => calendar.external_id,
               'required_contact_fields' => [], 'reminder_1' => { 'enabled' => false }, 'reminder_2' => { 'enabled' => false }
             } })
    end
    let(:client) { instance_double(Integrations::GoogleCalendar::Client) }
    let(:conversation) { Conversation.find_by!(inbox: inbox) }
    let(:context) { Struct.new(:state).new({ conversation: { id: conversation.id } }) }

    around { |example| travel_to(Time.iso8601('2030-01-14T12:00:00-05:00')) { example.run } }

    before do
      create(:captain_inbox, captain_assistant: assistant, inbox: inbox)
      allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
      allow(client).to receive_messages(free_busy: { 'doctor' => [] }, list_events: [], get_event: { 'attendees' => [] })
      allow(client).to receive(:create_event) do |**attributes|
        { 'id' => SecureRandom.hex(8), 'summary' => attributes[:summary],
          'start' => { 'dateTime' => attributes[:start_at].iso8601 }, 'end' => { 'dateTime' => attributes[:end_at].iso8601 } }
      end
      deliver(type: 'text', text: { body: 'Hola, quiero una cita' })
    end

    def service(name, minutes, people)
      account.calendar_services.create!(name: name, duration_minutes: minutes).tap do |record|
        people.each { |person| record.calendar_service_resources.create!(account: account, calendar_resource: person) }
      end
    end

    def deliver(message)
      base = { id: "wamid.#{SecureRandom.uuid}", from: '593991230000', timestamp: Time.current.to_i.to_s }
      params = { object: 'whatsapp_business_account', entry: [{ changes: [{ value: {
        contacts: [{ wa_id: '593991230000', profile: { name: 'Camila' } }], messages: [base.merge(message)]
      } }] }] }.with_indifferent_access
      Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: inbox, params: params).perform
      Conversation.find_by(inbox: inbox).messages.incoming.order(:id).last
    end

    # The customer taps an offered button: what the team and the assistant read is the stored content of that message.
    def tap_button(value)
      deliver(type: 'interactive', interactive: { type: 'button_reply', button_reply: { id: value, title: value.split(' · ').last.truncate(20) } })
    end

    def say(text) = deliver(type: 'text', text: { body: text })

    def run(tool, message, **params)
      context.state[:responding_to_message_id] = message.id
      result = tool.new(assistant).perform(context, **params)
      [result, Captain::QuickReplies.take(conversation, responding_to: message.id)]
    end

    def values(items) = items&.pluck('value')

    def history = conversation.messages.incoming.pluck(:content).join("\n")

    # From the confirmation question to the booked appointment, tapping every button.
    def finish_booking(items)
      slot = tap_button(values(items).first)
      _text, yes_items = run(Captain::Tools::ProposeAppointmentTool, slot, start: slot.content)
      yes = tap_button(values(yes_items).first)
      booked, = run(Captain::Tools::BookAppointmentTool, yes, start: yes.content, customer_confirmed: true)
      booked
    end

    it 'A: changing the service and choosing the person again offers new options each time and books the last choice', :aggregate_failures do
      consulta = service('Consulta', 30, [ana, beto])
      limpieza = service('Limpieza', 45, [ana, beto])
      first = say('Quiero una cita')
      _text, items = run(Captain::Tools::CheckAvailabilityTool, first)
      expect(values(items)).to eq(%w[Consulta Limpieza])

      message = tap_button('Consulta')
      _text, items = run(Captain::Tools::CheckAvailabilityTool, message)
      expect(values(items)).to eq(['Consulta · Ana', 'Consulta · Beto'])

      message = say('Mejor una limpieza')
      _text, items = run(Captain::Tools::CheckAvailabilityTool, message, calendar_service_id: limpieza.id)
      expect(values(items)).to eq(['Limpieza · Ana', 'Limpieza · Beto'])

      message = tap_button('Limpieza · Ana')
      tapped = Captain::QuickReplies.choice(conversation, message.content)
      expect(tapped).to include('calendar_service_id' => limpieza.id, 'calendar_resource_id' => ana.id)
      _text, items = run(Captain::Tools::CheckAvailabilityTool, message, from_date: '2030-01-15', to_date: '2030-01-15')
      expect(values(items)).to all(end_with('· Limpieza · Ana'))
      expect(finish_booking(items)).to include('quedó agendada')

      expect(account.calendar_events.count).to eq(1)
      expect(account.calendar_events.first).to have_attributes(calendar_service_id: limpieza.id, calendar_resource_id: ana.id)
      expect(history).not_to match(/\bid\b|=\d|\bS\d+P\d+\b|[0-9a-f]{12}/)
      expect(consulta.reload).to be_persisted
    end

    it 'B: two services with the same name show their duration on the buttons and the tapped one is booked', :aggregate_failures do
      short = service('Consulta', 30, [ana])
      long = service('Consulta', 45, [ana])
      first = say('Quiero una cita')
      text, items = run(Captain::Tools::CheckAvailabilityTool, first)
      expect(values(items)).to eq(['Consulta · 30 min', 'Consulta · 45 min'])
      expect(items.pluck('title')).to eq(['Consulta · 30 min', 'Consulta · 45 min'])
      expect(text).to include("calendar_service_id=#{short.id}", "calendar_service_id=#{long.id}")

      message = tap_button(values(items).last)
      _text, items = run(Captain::Tools::CheckAvailabilityTool, message, from_date: '2030-01-15', to_date: '2030-01-15')
      expect(values(items).first).to match(/\A\S+ \d+ ene · \d\d:\d\d · Consulta · 45 min · Ana\z/)
      expect(finish_booking(items)).to include('quedó agendada')

      expect(account.calendar_events.first).to have_attributes(calendar_service_id: long.id)
      expect(history).not_to match(/=\d|\bS\d+P\d+\b|[0-9a-f]{12}/)
    end

    it 'B: options that share name and duration are numbered on the buttons' do
      service('Consulta', 30, [ana])
      service('Consulta', 30, [ana])
      text, items = run(Captain::Tools::CheckAvailabilityTool, say('Quiero una cita'))
      expect(values(items)).to eq(['Consulta · 30 min (1)', 'Consulta · 30 min (2)'])
      expect(text).not_to include('handoff')
    end

    it 'B: two people with the same name are numbered and the tapped one is booked', :aggregate_failures do
      twin = account.calendar_resources.create!(name: 'Ana', kind: 'team', calendar_connection_calendar: calendar)
      service('Consulta', 30, [ana, twin])
      _text, items = run(Captain::Tools::CheckAvailabilityTool, say('Quiero una cita'))
      expect(values(items)).to eq(['Consulta · Ana (1)', 'Consulta · Ana (2)'])
      expect(items.pluck('title')).to eq(['Ana (1)', 'Ana (2)'])

      message = tap_button(values(items).last)
      _text, items = run(Captain::Tools::CheckAvailabilityTool, message, from_date: '2030-01-15', to_date: '2030-01-15')
      expect(values(items).first).to match(/· Consulta · Ana \(2\)\z/)
      expect(finish_booking(items)).to include('quedó agendada')
      expect(account.calendar_events.first).to have_attributes(calendar_resource_id: twin.id)
    end

    it 'B: long names that look alike once shortened keep their number on the 20 letter title' do
      service('Limpieza dental profunda A', 30, [ana])
      service('Limpieza dental profunda B', 30, [ana])
      _text, items = run(Captain::Tools::CheckAvailabilityTool, say('Quiero una cita'))
      expect(items.pluck('title').map(&:length)).to all(be <= 20)
      expect(items.pluck('title').uniq.size).to eq(2)
      expect(values(items).uniq.size).to eq(2)
    end
  end
end

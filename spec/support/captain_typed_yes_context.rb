RSpec.shared_context 'with a typed yes conversation' do
  let(:account) { create(:account, locale: 'es') }
  let(:connection) do
    CalendarConnection.create!(account: account, provider: 'google', email: 'agenda@example.com', refresh_token: 'refresh',
                               access_token: 'access', access_token_expires_at: 1.hour.from_now)
  end
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'cal-1', summary: 'Main', is_enabled: true) }
  let(:assistant) do
    config = { 'enabled' => true, 'calendar_connection_id' => connection.id, 'calendar_id' => 'cal-1' }
    create(:captain_assistant, account: account, name: 'Asistente', config: { 'appointments' => config })
  end
  let(:inbox) { create(:inbox, account: account) }
  let(:captain_inbox) { create(:captain_inbox, captain_assistant: assistant, inbox: inbox) }
  let(:contact) { create(:contact, account: account, name: 'Ana Pérez', email: 'ana@example.com', phone_number: '+593991234567') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client) }

  def local_event(attrs = {})
    first = Time.zone.parse('2030-01-15T10:00:00-05:00')
    CalendarEvent.create!({ account: account, calendar_connection: connection, external_calendar_id: 'cal-1',
                            google_event_id: "local-#{SecureRandom.hex(4)}", summary: 'Existing',
                            start_at: first, end_at: first + 30.minutes }.merge(attrs))
  end

  # Monday 2030-01-14 12:00 in Guayaquil (UTC-5, the fallback account timezone).
  around { |example| travel_to(Time.zone.parse('2030-01-14T12:00:00-05:00')) { example.run } }

  before do
    calendar
    captain_inbox
    created = 0
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_events).and_return([])
    allow(client).to receive(:create_event) do |**kwargs|
      created += 1
      { 'id' => "g-#{created}", 'etag' => '"e"', 'summary' => kwargs[:summary],
        'start' => { 'dateTime' => kwargs[:start_at].iso8601 }, 'end' => { 'dateTime' => kwargs[:end_at].iso8601 } }
    end
    allow(client).to receive(:update_event) do |**kwargs|
      { 'id' => kwargs[:event_id], 'etag' => '"e2"', 'summary' => kwargs[:summary],
        'start' => { 'dateTime' => kwargs[:start_at].iso8601 }, 'end' => { 'dateTime' => kwargs[:end_at].iso8601 } }
    end
    allow(client).to receive(:get_event) do |event_id:, **|
      record = connection.calendar_events.find_by!(google_event_id: event_id)
      { 'id' => event_id, 'etag' => record.etag, 'summary' => record.summary,
        'start' => { 'dateTime' => record.start_at.iso8601 }, 'end' => { 'dateTime' => record.end_at.iso8601 } }
    end
  end

  after do
    Redis::Alfred.delete(format(Redis::RedisKeys::CALENDAR_BOOKING_LOCK, account_id: account.id, calendar_id: 'cal-1'))
    %w[own-1 own-2 g-1 g-2].each { |id| Redis::Alfred.delete(format(Redis::RedisKeys::CALENDAR_EVENT_LOCK, account_id: account.id, event_id: id)) }
  end

  let(:start) { '2030-01-15T10:00:00-05:00' }
  let(:buttons) { true }
  let(:book) { Captain::Tools::BookAppointmentTool.new(assistant) }
  let(:propose) { Captain::Tools::ProposeAppointmentTool.new(assistant) }

  before { allow(Captain::QuickReplies).to receive(:supported?).and_return(buttons) }

  def say(text)
    conversation.messages.create!(message_type: :incoming, content: text, account: account, inbox: inbox, sender: contact)
  end

  def context_for(message) = Struct.new(:state).new({ conversation: { id: conversation.id }, responding_to_message_id: message.id })

  # Captain proposes `time` (as in a real turn: the tool, then its reply with the buttons) and the customer answers `text`.
  def proposal_then_customer_says(text, time: start, event_id: nil, with_buttons: buttons)
    asked = say('Quiero una cita')
    propose.perform(context_for(asked), start: time, event_id: event_id)
    items = Captain::QuickReplies.take(conversation, responding_to: asked.id)
    attributes = with_buttons && items ? { content_type: :input_select, content_attributes: { items: items } } : {}
    conversation.messages.create!(message_type: :outgoing, content: '¿Te reservo el martes?', account: account, inbox: inbox, sender: assistant,
                                  **attributes)
    context_for(say(text))
  end
end

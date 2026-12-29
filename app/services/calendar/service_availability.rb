class Calendar::ServiceAvailability
  GOOGLE_BATCH_SIZE = 50
  CONCURRENCY = 4
  MAX_RANGE = 31.days
  REMOTE_ERRORS = [Integrations::GoogleCalendar::Client::Error, Timeout::Error, SocketError, SystemCallError,
                   IOError, OpenSSL::SSL::SSLError, RuntimeError].freeze

  def initialize(account:, user:)
    @account = account
    @user = user
  end

  def perform(service_id:, from:, to:, person_id: nil, place_id: nil)
    @service = @account.calendar_services.active.find(service_id)
    parse_range!(from, to)
    people = selected_people(person_id)
    permitted_calendars = Calendar::Access.new(account: @account, user: @user).booking_calendars
    place = @service.booking_place(place_id, calendars: permitted_calendars)
    validate_selection!(people, place)

    calendars = (people + [place]).compact.map(&:calendar_connection_calendar).uniq(&:id)
    snapshots = calendar_slots(calendars)
    { payload: resource_slots(people.presence || [nil], place, snapshots),
      unavailable_calendar_ids: calendars.reject { |calendar| snapshots.key?(calendar.id) }.map(&:id) }
  rescue ArgumentError
    raise Integrations::GoogleCalendar::EventService::InvalidRange
  end

  private

  def selected_people(id)
    people = @service.calendar_resources.active.where.not(kind: 'place').includes(calendar_connection_calendar: :calendar_connection)
    people = Calendar::Access.new(account: @account, user: @user).resources(people)
    id ? [people.find(id)] : people.order(:id).to_a
  end

  def validate_selection!(people, place)
    Calendar::Access.new(account: @account, user: @user).authorize!(place.calendar_connection_calendar) if place
    return if people.any?

    raise Integrations::GoogleCalendar::EventService::InvalidRange unless place && @service.place_only?
  end

  def parse_range!(from, to)
    zone = Integrations::GoogleCalendar::Timezone.for(@account)
    @first = Integrations::GoogleCalendar::Timezone.parse(from, zone: zone)
    @last = Integrations::GoogleCalendar::Timezone.parse(to, zone: zone)
    raise Integrations::GoogleCalendar::EventService::InvalidRange unless @last > @first && @last - @first <= MAX_RANGE
  end

  def resource_slots(people, place, snapshots)
    rows = people.flat_map do |person|
      calendar = (person || place).calendar_connection_calendar
      slots = snapshots.fetch(calendar.id, [])
      slots &= room_slots_for(place, snapshots) if person && place
      slots.map { |slot| slot_with_resources(slot, person, place) }
    end
    rows.sort_by { |slot| [slot[:start], slot[:calendar_resource_id].to_i] }
  end

  def slot_with_resources(slot, person, place)
    booking = Calendar::BookingResources.new(account: @account, service: @service, person: person, place: place)
    calendar = booking.primary_calendar
    slot.merge(calendar_resource_id: person&.id, calendar_place_id: place&.id, summary: booking.summary,
               connection_id: calendar.calendar_connection_id, calendar_id: calendar.external_id)
  end

  def room_slots_for(place, snapshots)
    snapshots.fetch(place.calendar_connection_calendar_id, [])
  end

  # Each distinct calendar is read once, using a bounded pool so a remote timeout cannot suppress healthy results.
  def calendar_slots(calendars)
    results = {}
    mutex = Mutex.new
    queue = Queue.new
    groups = calendars.group_by(&:calendar_connection_id).values.flat_map { |group| group.each_slice(GOOGLE_BATCH_SIZE).to_a }
    groups.each { |group| queue << group }
    workers = Array.new([CONCURRENCY, groups.size].min) { availability_worker(queue, results, mutex) }
    workers.each(&:value)
    results
  end

  def availability_worker(queue, results, mutex)
    Thread.new do
      Rails.application.executor.wrap do
        loop do
          group = queue.pop(true)
          snapshots = ActiveRecord::Base.connection_pool.with_connection { connection_slots(group) }
          mutex.synchronize { results.merge!(snapshots) }
        end
      rescue ThreadError
        nil
      end
    end
  end

  def connection_slots(group)
    healthy = enabled_calendars(group)
    return {} if healthy.empty?

    engine = Integrations::GoogleCalendar::EventService.new(account: @account, user: @user, connection: healthy.first.calendar_connection)
    remote = engine.send(:client).free_busy(calendar_ids: healthy.map(&:external_id), time_min: @first.iso8601, time_max: @last.iso8601)
    healthy.select { |calendar| remote.key?(calendar.external_id) }.to_h do |calendar|
      [calendar.id, checked_calendar_slots(engine, calendar, remote.fetch(calendar.external_id))]
    end.compact
  rescue *REMOTE_ERRORS => e
    Rails.logger.warn("Calendar availability failed for connection #{group.first.calendar_connection_id}: #{e.class}")
    {}
  end

  def checked_calendar_slots(engine, calendar, busy)
    slots_for(engine, calendar, busy)
  rescue Integrations::GoogleCalendar::EventService::CalendarNotEnabled
    nil
  end

  def enabled_calendars(group)
    group.select { |calendar| calendar.is_enabled? && calendar.calendar_connection.is_active? }
  end

  def slots_for(engine, calendar, busy)
    engine.available_slots(calendar_id: calendar.external_id, from: @first, to: @last, duration: @service.duration_minutes,
                           buffer_minutes: @service.buffer_minutes, min_notice_minutes: @service.min_notice_minutes,
                           step_minutes: 5, google_busy: busy)
          .select { |slot| Time.iso8601(slot[:start]) <= Time.current + @service.booking_window_days.days }
  end
end

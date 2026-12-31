class Captain::AppointmentSelection
  KEYS = %i[calendar_service_id calendar_resource_id calendar_place_id].freeze
  attr_reader :service, :person, :place, :question, :options

  # With a calendar the choices and the slots are limited to what that calendar offers.
  def initialize(account, attributes = {}, calendar: nil)
    @account = account
    @calendar = calendar
    @attributes = attributes.symbolize_keys
    @options = []
    resolve
  end

  def ready? = question.nil?

  def attributes
    { calendar_service_id: service&.id, calendar_resource_id: person&.id, calendar_place_id: place&.id }.compact
  end

  def available_slots(from:, to:, user:)
    slots = Calendar::ServiceAvailability.new(account: @account, user: user).perform(
      service_id: service.id, person_id: person&.id, place_id: place&.id, from: from.iso8601, to: to.iso8601
    ).fetch(:payload)
    slots = slots.select { |slot| calendar_resource_ids.include?(slot[:calendar_resource_id] || slot[:calendar_place_id]) } if @calendar
    slots.uniq { |slot| slot[:start] }
  end

  private

  def resolve
    @service = choose(services_scope, :calendar_service_id, 'service')
    return if question

    people = scoped_resources.where.not(kind: 'place').order(:id)
    @person = if @attributes[:calendar_resource_id] || service.selection_mode_customer_choice?
                choose(people, :calendar_resource_id, 'person', optional: service.place_only?)
              end
    return if question

    @place = choose(scoped_resources.where(kind: 'place').order(:id), :calendar_place_id, 'place', optional: true)
  end

  def services_scope
    scope = @account.calendar_services.active.order(:id)
    return scope unless @calendar

    scope.where(id: CalendarServiceResource.where(calendar_resource_id: calendar_resource_ids).select(:calendar_service_id))
  end

  def scoped_resources
    scope = service.calendar_resources.active
    @calendar ? scope.where(calendar_connection_calendar_id: @calendar.id) : scope
  end

  def calendar_resource_ids
    @calendar_resource_ids ||= @account.calendar_resources.where(calendar_connection_calendar_id: @calendar.id).pluck(:id)
  end

  def choose(scope, key, question, optional: false)
    return scope.find(@attributes[key]) if @attributes[key]

    records = scope.to_a
    return records.first if records.one? || (records.empty? && optional)

    @question = question
    @options = records.map { |record| { id: record.id, name: record.name } }
    nil
  end
end

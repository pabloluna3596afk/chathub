class Captain::AppointmentSelection
  KEYS = %i[calendar_service_id calendar_resource_id calendar_place_id].freeze
  attr_reader :service, :person, :place, :question, :options

  def initialize(account, attributes = {})
    @account = account
    @attributes = attributes.symbolize_keys
    @options = []
    resolve
  end

  def ready? = question.nil?

  def attributes
    { calendar_service_id: service&.id, calendar_resource_id: person&.id, calendar_place_id: place&.id }.compact
  end

  def available_slots(from:, to:, user:)
    Calendar::ServiceAvailability.new(account: @account, user: user).perform(
      service_id: service.id, person_id: person&.id, place_id: place&.id, from: from.iso8601, to: to.iso8601
    ).fetch(:payload).uniq { |slot| slot[:start] }
  end

  private

  def resolve
    @service = choose(@account.calendar_services.active.order(:id), :calendar_service_id, 'service')
    return if question

    people = service.calendar_resources.active.where.not(kind: 'place').order(:id)
    @person = if @attributes[:calendar_resource_id] || service.selection_mode_customer_choice?
                choose(people, :calendar_resource_id, 'person', optional: service.place_only?)
              end
    return if question

    @place = choose(service.calendar_resources.active.where(kind: 'place').order(:id), :calendar_place_id, 'place', optional: true)
  end

  # What tells apart two options of the same name, when they have one: the length of a service.
  def option_detail(record)
    "#{record.duration_minutes} min" if record.respond_to?(:duration_minutes)
  end

  def choose(scope, key, question, optional: false)
    return scope.find(@attributes[key]) if @attributes[key]

    records = scope.to_a
    return records.first if records.one? || (records.empty? && optional)

    @question = question
    @options = records.map { |record| { id: record.id, name: record.name, detail: option_detail(record) } }
    nil
  end
end

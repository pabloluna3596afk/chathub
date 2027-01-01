class Captain::AppointmentSelection
  KEYS = %i[calendar_service_id calendar_resource_id calendar_place_id].freeze
  attr_reader :service, :person, :place, :question, :options

  # How the customer names an option: its name, plus what tells it apart from another option with the same name (the length
  # of a service) or, when nothing does, its number among them ("Ana (2)"). Only the name is ever shortened to fit a
  # WhatsApp button (20 letters), list row (24) or reply value (200): the part that tells options apart is kept.
  Label = Struct.new(:name, :suffix) do
    def to_s(max = nil)
      text = name.to_s.squish
      return "#{text}#{suffix}" if max.nil? || text.length + suffix.length <= max

      "#{text.truncate([max - suffix.length, 1].max, omission: '…')}#{suffix}"
    end

    def blank?
      name.blank?
    end

    # The same label behind a position: "2. Ana (2)", for the rare options whose shortened labels still look alike.
    def numbered(position)
      Label.new("#{position}. #{name}", suffix)
    end
  end

  def initialize(account, attributes = {})
    @account = account
    @attributes = attributes.symbolize_keys
    @options = []
    resolve
  end

  def ready?
    question.nil?
  end

  def attributes
    { calendar_service_id: service&.id, calendar_resource_id: person&.id, calendar_place_id: place&.id }.compact
  end

  def service_label
    label_for(service, @account.calendar_services.active)
  end

  def person_label
    label_for(person, people) if person
  end

  def place_label
    label_for(place, places) if place
  end

  # The agenda could not be read (Google down, calendar off): that is not "no free times", and no time may be offered as free.
  class AgendaUnavailable < StandardError; end

  # Free times of the service. When there are none and some calendar could not be read, the answer is that the agenda cannot be
  # consulted (AgendaUnavailable), not that there is no room. Times from calendars that did answer are still free times.
  def available_slots(from:, to:, user:)
    result = Calendar::ServiceAvailability.new(account: @account, user: user).perform(
      service_id: service.id, person_id: person&.id, place_id: place&.id, from: from.iso8601, to: to.iso8601
    )
    slots = result.fetch(:payload).uniq { |slot| slot[:start] }
    raise AgendaUnavailable, 'calendars could not be read' if slots.empty? && result[:unavailable_calendar_ids].present?

    slots
  end

  private

  def people
    service.calendar_resources.active.where.not(kind: 'place').order(:id)
  end

  def places
    service.calendar_resources.active.where(kind: 'place').order(:id)
  end

  def resolve
    @service = choose(@account.calendar_services.active.order(:id), :calendar_service_id, 'service')
    return if question

    @person = if @attributes[:calendar_resource_id] || service.selection_mode_customer_choice?
                choose(people, :calendar_resource_id, 'person', optional: service.place_only?)
              end
    return if question

    @place = choose(places, :calendar_place_id, 'place', optional: true)
  end

  # What tells apart two options of the same name, when they have one: the length of a service.
  def option_detail(record)
    "#{record.duration_minutes} min" if record.respond_to?(:duration_minutes)
  end

  # Labels of every record of a list, numbered by their place in the whole list so a number never changes between offers.
  def labels(records)
    records.to_a.group_by { |record| record.name.to_s.squish.downcase }.values.each_with_object({}) do |same, result|
      same.each_with_index { |record, index| result[record.id] = Label.new(record.name, label_suffix(same, index)) }
    end
  end

  def label_suffix(same, index)
    return '' if same.one?

    details = same.map { |record| option_detail(record) }
    number = " (#{index + 1})" unless details.none?(&:blank?) && details.uniq.size == details.size
    "#{" · #{details[index]}" if details[index].present?}#{number}"
  end

  def label_for(record, scope)
    labels(scope)[record.id] || Label.new(record.name, '')
  end

  # A choice that no longer exists is never replaced by the one that is left: that would book someone else. The options
  # are offered again instead.
  def choose(scope, key, question, optional: false)
    chosen = scope.find_by(id: @attributes[key]) if @attributes[key]
    return chosen if chosen

    records = scope.to_a
    return records.first if default_choice?(records, key, optional)

    @question = question
    all = labels(records)
    @options = records.map { |record| { id: record.id, name: record.name, label: all.fetch(record.id) } }
    nil
  end

  def default_choice?(records, key, optional)
    (@attributes[key].blank? && records.one?) || (records.empty? && optional)
  end
end

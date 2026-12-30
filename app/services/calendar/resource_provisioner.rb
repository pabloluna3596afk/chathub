class Calendar::ResourceProvisioner
  class Pending < StandardError; end

  def initialize(account:, connection:, request_id:, attributes:)
    @account = account
    @connection = connection
    @request_id = request_id
    @attributes = attributes
    @digest = Digest::SHA256.hexdigest(attributes.sort.to_h.to_json)
    @marker = "chathub:calendar-resource:#{account.id}:#{request_id}"
  end

  def perform
    validate_attributes!
    existing = completed_resource
    return existing if existing

    token = Integrations::GoogleCalendar::TokenService.new(connection: @connection).access_token
    client = Integrations::GoogleCalendar::Client.new(token)
    calendar = client.list_calendars.find { |item| item['description'] == @marker }
    first_attempt, saved = claim
    return @account.calendar_resources.find(saved.fetch('resource_id')) if saved['resource_id']

    calendar ||= insert_calendar(client, first_attempt)
    persist(calendar)
  end

  private

  def validate_attributes!
    calendar = @connection.connection_calendars.new(account: @account, is_enabled: true)
    candidate = @account.calendar_resources.new(@attributes.merge('calendar_connection_calendar' => calendar))
    raise ActiveRecord::RecordInvalid, candidate unless candidate.valid?
  end

  def completed_resource
    saved = @account.settings.fetch('calendar_resource_requests', {})[@request_id]
    return unless saved

    validate_request!(saved)
    @account.calendar_resources.find(saved.fetch('resource_id')) if saved['resource_id']
  end

  def validate_request!(saved)
    raise ArgumentError unless saved.fetch('digest') == @digest && saved.fetch('connection_id') == @connection.id
  end

  def insert_calendar(client, first_attempt)
    raise Pending unless first_attempt

    client.create_calendar(summary: @attributes.fetch('name'), description: @marker,
                           timezone: Integrations::GoogleCalendar::Timezone.for(@account).tzinfo.name)
  end

  def claim
    @account.with_lock do
      requests = @account.settings.fetch('calendar_resource_requests', {})
      saved = requests[@request_id]
      if saved
        validate_request!(saved)

        next [false, saved]
      end
      saved = { 'connection_id' => @connection.id, 'digest' => @digest }
      @account.update!(settings: @account.settings.merge('calendar_resource_requests' => requests.merge(@request_id => saved)))
      [true, saved]
    end
  end

  def persist(remote)
    @account.with_lock do
      requests = @account.settings.fetch('calendar_resource_requests')
      saved = requests.fetch(@request_id)
      next @account.calendar_resources.find(saved.fetch('resource_id')) if saved['resource_id']

      calendar = @connection.connection_calendars.find_or_initialize_by(external_id: remote.fetch('id'))
      calendar.assign_attributes(account: @account, summary: remote.fetch('summary'), is_enabled: true,
                                 hour_start: 8, hour_end: 18, working_days: [1, 2, 3, 4, 5])
      calendar.save!
      resource = create_resource(calendar)
      requests[@request_id] = saved.merge('resource_id' => resource.id)
      @account.update!(settings: @account.settings.merge('calendar_resource_requests' => requests))
      resource
    end
  end

  def create_resource(calendar)
    resource = @account.calendar_resources.create!(@attributes.merge('calendar_connection_calendar' => calendar))
    Calendar::ScheduleSettings.new(@account).register!(calendar)
    unless resource.kind_place?
      @account.calendar_services.active.find_each do |service|
        service.calendar_service_resources.create!(account: @account, calendar_resource: resource)
      end
    end
    resource
  end
end

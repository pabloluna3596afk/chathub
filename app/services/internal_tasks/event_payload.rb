class InternalTasks::EventPayload
  FIELDS = %i[
    id title description blocked_reason status priority metadata conversation_id task_template_id
    assigned_to_id team_id depends_on_task_id source_message_id account_id
  ].freeze
  TIME_FIELDS = %i[due_at claimed_at started_at completed_at created_at updated_at].freeze

  def initialize(task)
    @task = task
  end

  def as_json(include_events: false)
    data = attributes.merge(associations)
    data[:events] = events if include_events
    data
  end

  private

  def attributes
    data = @task.attributes.symbolize_keys.slice(*FIELDS)
    TIME_FIELDS.each { |field| data[field] = @task.public_send(field)&.to_i }
    data
  end

  def associations
    data = {}
    data[:conversation] = conversation if @task.conversation
    %i[created_by assigned_to].each do |field|
      person = @task.public_send(field)
      data[field] = person.push_event_data if person
    end
    data[:team] = @task.team.slice(:id, :name).symbolize_keys if @task.team
    data[:task_template] = @task.task_template.slice(:id, :key, :title, :metadata_schema).symbolize_keys if @task.task_template
    data
  end

  def conversation
    chat = @task.conversation
    {
      id: chat.display_id, contact_name: chat.contact&.name,
      contact_id: chat.contact_id, inbox_id: chat.inbox_id, thumbnail: chat.contact&.avatar_url
    }
  end

  def events
    @task.events.sort_by(&:created_at).map do |event|
      {
        id: event.id, event_type: event.event_type, metadata: event.metadata,
        created_at: event.created_at.to_i, user: event.user&.push_event_data
      }.compact
    end
  end
end

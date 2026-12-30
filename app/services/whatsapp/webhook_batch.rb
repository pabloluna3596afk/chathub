class Whatsapp::WebhookBatch
  EVENT_KEYS = %i[messages statuses message_echoes calls].freeze
  CONTACT_KEYS = %i[wa_id user_id parent_user_id].freeze
  MESSAGE_CONTACT_KEYS = %i[from from_user_id from_parent_user_id to to_user_id to_parent_user_id].freeze

  def initialize(params)
    @params = params
  end

  def split
    return split_value(@params) if @params[:entry].blank?

    @params[:entry].flat_map do |entry|
      entry.fetch(:changes).flat_map do |change|
        split_value(change.fetch(:value, {})).map do |value|
          @params.merge(entry: [entry.merge(changes: [change.merge(value: value)])])
        end
      end
    end
  end

  private

  def split_value(value)
    systems, messages = value.fetch(:messages, []).partition { |message| message[:type] == 'system' }
    events = events_for(value, messages)
    system_only = systems.any? && messages.empty?
    return [value] if events.size + (system_only ? 1 : 0) <= 1

    parts = events.map { |key, event| split_event(value, key, event, systems) }
    parts << value.except(*EVENT_KEYS).merge(messages: systems) if system_only
    parts
  end

  def events_for(value, messages)
    EVENT_KEYS.flat_map do |key|
      items = key == :messages ? messages : value.fetch(key, [])
      items.map { |event| [key, event] }
    end
  end

  def split_event(value, key, event, systems)
    item = value.except(*EVENT_KEYS).merge(key => [event])
    # Rotation stays before contact lookup, under this message's existing sender lock.
    item[:messages].concat(systems) if key == :messages
    item[:contacts] = contacts_for(value[:contacts], event) if value.key?(:contacts) && %i[messages message_echoes].include?(key)
    item
  end

  def contacts_for(contacts, event)
    identifiers = event.values_at(*MESSAGE_CONTACT_KEYS).compact
    contacts.select { |contact| contact.values_at(*CONTACT_KEYS).compact.intersect?(identifiers) }
  end
end

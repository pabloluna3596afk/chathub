class DataExports::Conversations::Rows
  LABELS_COLUMN = 'labels'.freeze
  LABELS_DELIMITER = ','.freeze
  TEXT_FORCE_HEADERS = %w[contact_phone contact_document_number display_id].freeze
  ASSOCIATIONS = [:assignee, :ai_assignee, :team, :inbox, :contact].freeze
  DATE_COLUMNS = %w[created_at last_activity_at].freeze
  READERS = {
    'display_id' => [:display_id], 'created_at' => [:created_at], 'last_activity_at' => [:last_activity_at], 'status' => [:status],
    'team' => [:team, :name], 'inbox' => [:inbox, :name], 'channel' => [:inbox, :channel_type],
    'contact_name' => [:contact, :name], 'contact_email' => [:contact, :email], 'contact_phone' => [:contact, :phone_number],
    'contact_document_number' => [:contact, :document_number], 'conversation_id' => [:id]
  }.freeze

  attr_reader :headers

  def initialize(account:, columns: nil)
    @account = account
    @headers = columns || export_headers
  end

  def available_columns
    export_headers
  end

  def for_batch(conversations)
    @conversation_labels_by_id = nil
    ActiveRecord::Associations::Preloader.new(records: conversations, associations: ASSOCIATIONS).call
    preload_conversation_labels(conversations) if headers.include?(LABELS_COLUMN)
    conversations.map { |conversation| headers.map { |header| value_for_header(conversation, header) } }
  end

  private

  def value_for_header(conversation, header)
    return calculated_value(conversation, header) unless READERS.key?(header)

    value = READERS.fetch(header).reduce(conversation) { |record, reader| record&.public_send(reader) }
    return format_datetime(value) if DATE_COLUMNS.include?(header)
    return value.to_s.delete_prefix('Channel::') if header == 'channel'

    value
  end

  def calculated_value(conversation, header)
    case header
    when 'url' then conversation_url(conversation)
    when 'status_label' then status_label(conversation)
    when 'assignee' then assignee_name(conversation)
    when LABELS_COLUMN then conversation_labels_by_id.fetch(conversation.id, []).join(LABELS_DELIMITER)
    else custom_attribute_value(conversation, header)
    end
  end

  def assignee_name(conversation)
    conversation.assignee&.name || conversation.ai_assignee&.name
  end

  def format_datetime(value)
    value.present? ? value.in_time_zone.strftime('%Y-%m-%d %H:%M:%S') : ''
  end

  def export_headers
    [
      'display_id', 'url', 'created_at', 'last_activity_at',
      'status', 'status_label', 'assignee', 'team', 'inbox', 'channel',
      'contact_name', 'contact_email', 'contact_phone', 'contact_document_number',
      LABELS_COLUMN
    ] + conversation_attribute_keys + contact_attribute_headers
  end

  def conversation_attribute_keys
    @conversation_attribute_keys ||= @account.custom_attribute_definitions
                                             .conversation_attribute
                                             .order(featured: :desc, attribute_display_name: :asc)
                                             .pluck(:attribute_key)
  end

  def contact_attribute_keys
    @contact_attribute_keys ||= @account.custom_attribute_definitions
                                        .contact_attribute
                                        .order(featured: :desc, attribute_display_name: :asc)
                                        .pluck(:attribute_key)
  end

  def contact_attribute_headers
    contact_attribute_keys.map do |key|
      conversation_attribute_keys.include?(key) ? "contact_#{key}" : key
    end
  end

  def custom_attribute_value(conversation, header)
    return conversation.custom_attributes.to_h[header] if conversation_attribute_keys.include?(header)

    contact_key = header.start_with?('contact_') ? header.delete_prefix('contact_') : header
    return unless contact_attribute_keys.include?(contact_key)

    conversation.contact&.custom_attributes.to_h[contact_key]
  end

  def status_label(conversation)
    locale = @account.locale.presence || I18n.default_locale
    I18n.with_locale(locale) do
      return @account.resolved_status_label_word if conversation.resolved?

      I18n.t(
        "conversations.activity.status_labels.#{conversation.status}",
        default: conversation.status.to_s.humanize
      )
    end
  end

  def conversation_url(conversation)
    "#{ENV.fetch('FRONTEND_URL', nil)}/app/accounts/#{@account.id}/conversations/#{conversation.display_id}"
  end

  def preload_conversation_labels(records)
    conversation_ids = records.map(&:id)
    return if conversation_ids.blank?

    ActsAsTaggableOn::Tagging
      .joins(:tag)
      .where(context: LABELS_COLUMN, taggable_type: 'Conversation', taggable_id: conversation_ids)
      .where(tags: { name: approved_labels })
      .pluck(:taggable_id, 'tags.name')
      .each { |conversation_id, label| conversation_labels_by_id[conversation_id] << label }
  end

  def approved_labels
    @approved_labels ||= @account.labels.pluck(:title)
  end

  def conversation_labels_by_id
    @conversation_labels_by_id ||= Hash.new { |hash, id| hash[id] = [] }
  end
end

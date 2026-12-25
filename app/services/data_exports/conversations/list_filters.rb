class DataExports::Conversations::ListFilters
  ASSOCIATIONS = { 'inbox_id' => :inboxes, 'team_id' => :teams }.freeze
  CHOICES = {
    'status' => Conversation.statuses.keys + ['all'],
    'assignee_type' => %w[all me unassigned assigned],
    'conversation_type' => %w[all mention participating unattended captain],
    'captain_tab' => %w[now passed resolved all]
  }.freeze
  KEYS = (ASSOCIATIONS.keys + CHOICES.keys + ['labels']).freeze

  def initialize(account, filters)
    @account = account
    @filters = filters
  end

  def validate!
    valid = @filters.is_a?(Hash) && @filters.all? { |key, value| valid_value?(key, value) }
    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_list_filters') unless valid
  end

  private

  def valid_value?(key, value)
    return CHOICES.fetch(key).include?(value) if CHOICES.key?(key)
    return valid_labels?(value) if key == 'labels'
    return false unless ASSOCIATIONS.key?(key) && value.is_a?(Integer) && value.positive?

    @account.public_send(ASSOCIATIONS.fetch(key)).exists?(id: value)
  end

  def valid_labels?(labels)
    return false unless labels.is_a?(Array) && labels.all?(String)

    @account.labels.where(title: labels).distinct.count(:title) == labels.uniq.size
  end
end

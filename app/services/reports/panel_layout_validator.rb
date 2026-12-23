class Reports::PanelLayoutValidator
  MINIMUM_LAYOUT = { 'number' => [1, 2], 'meter' => [1, 2], 'text' => [1, 1],
                     'line' => [2, 3], 'bars' => [2, 3], 'donut' => [2, 3], 'table' => [2, 2] }.freeze

  def initialize(definition:, account:, errors:, validate_recipients: true, saved_sharing: {})
    @definition = definition
    @account = account
    @errors = errors
    @validate_recipients = validate_recipients
    @saved_sharing = saved_sharing
  end

  def validate
    validate_sharing
    Array(@definition['widgets']).each_with_index do |widget, index|
      validate_position(widget, "widgets.#{index}") if widget.is_a?(Hash)
    end
  end

  private

  def validate_position(widget, path)
    return unless widget.key?('layout')

    layout = widget['layout']
    error("#{path}.layout", 'invalid_value') unless valid_layout?(layout, widget.dig('block', 'kind'))
  end

  def valid_layout?(layout, kind)
    return false unless layout.is_a?(Hash) && (layout.keys - %w[width height]).empty?
    return false unless MINIMUM_LAYOUT.key?(kind)

    width, height = layout.values_at('width', 'height')
    minimum_width, minimum_height = MINIMUM_LAYOUT.fetch(kind)
    width.is_a?(Integer) && width.between?(minimum_width, 4) && height.is_a?(Integer) && height.between?(minimum_height, 6)
  end

  def validate_sharing
    sharing = @definition.fetch('sharing', { 'mode' => 'admins' })
    return error('sharing', 'invalid_shape') unless valid_sharing?(sharing)

    validate_recipients(sharing, 'team_ids', 'teams', @account.teams)
    validate_recipients(sharing, 'agent_ids', 'agents', @account.account_users)
    key = { 'teams' => 'team_ids', 'agents' => 'agent_ids' }[sharing['mode']]
    error("sharing.#{key}", 'invalid_value') if key && sharing.fetch(key, []).blank?
  end

  def valid_sharing?(sharing)
    sharing.is_a?(Hash) && (sharing.keys - %w[mode team_ids agent_ids]).empty? &&
      %w[admins account teams agents].include?(sharing['mode'])
  end

  def validate_recipients(sharing, key, mode, relation)
    ids = sharing.fetch(key, [])
    return error("sharing.#{key}", 'invalid_value') unless valid_ids?(ids)

    error("sharing.#{key}", 'inactive_value') if sharing['mode'] != mode && ids.any?
    return unless @validate_recipients

    # Someone already saved may leave the account later; that must not block every other edit.
    added = ids - @saved_sharing.fetch(key, [])
    column = key == 'agent_ids' ? :user_id : :id
    error("sharing.#{key}", 'unavailable_resource') if relation.where(column => added).count != added.size
  end

  def valid_ids?(ids)
    ids.is_a?(Array) && ids.size <= 1000 && ids.all? { |id| id.is_a?(Integer) && id.positive? } && ids.uniq == ids
  end

  def error(path, code)
    @errors << { path: path, code: code }
  end
end

class Reports::PanelLayoutValidator
  def initialize(definition:, account:, errors:, validate_recipients: true)
    @definition = definition
    @account = account
    @errors = errors
    @validate_recipients = validate_recipients
  end

  def validate
    validate_sheets
    validate_sharing
    Array(@definition['widgets']).each_with_index do |widget, index|
      validate_position(widget, "widgets.#{index}") if widget.is_a?(Hash)
    end
  end

  private

  def validate_sheets
    @sheets = @definition.fetch('sheets', [{ 'id' => 'main', 'name' => 'Overview' }])
    return error('sheets', 'invalid_shape') unless @sheets.is_a?(Array) && @sheets.size.between?(1, 20)

    ids = []
    @sheets.each_with_index do |sheet, index|
      next error("sheets.#{index}", 'invalid_value') unless valid_sheet?(sheet)

      error("sheets.#{index}.id", 'duplicate_id') if ids.include?(sheet['id'])
      ids << sheet['id']
    end
    @sheet_ids = ids
  end

  def valid_sheet?(sheet)
    return false unless sheet.is_a?(Hash) && (sheet.keys - %w[id name]).empty?

    valid_string?(sheet['id'], 80) && valid_string?(sheet['name'], 60)
  end

  def valid_string?(value, length)
    value.is_a?(String) && value.strip.length.between?(1, length)
  end

  def validate_position(widget, path)
    error("#{path}.sheet_id", 'unavailable_field') unless Array(@sheet_ids).include?(widget.fetch('sheet_id', 'main'))
    return unless widget.key?('layout')

    layout = widget['layout']
    error("#{path}.layout", 'invalid_value') unless valid_layout?(layout)
  end

  def valid_layout?(layout)
    return false unless layout.is_a?(Hash) && (layout.keys - %w[width height]).empty?

    %w[width height].all? { |key| layout[key].is_a?(Integer) && layout[key].between?(1, 4) }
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
    column = key == 'agent_ids' ? :user_id : :id
    error("sharing.#{key}", 'unavailable_resource') if @validate_recipients && relation.where(column => ids).count != ids.size
  end

  def valid_ids?(ids)
    ids.is_a?(Array) && ids.size <= 1000 && ids.all? { |id| id.is_a?(Integer) && id.positive? } && ids.uniq == ids
  end

  def error(path, code)
    @errors << { path: path, code: code }
  end
end

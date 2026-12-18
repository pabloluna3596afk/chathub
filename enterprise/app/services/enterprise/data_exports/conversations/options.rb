module Enterprise::DataExports::Conversations::Options
  LICENSED_COLUMNS = {
    'sla' => %w[metrics:sla_policy_name metrics:sla_status],
    'captain_integration' => ['metrics:last_captain_handoff_at']
  }.freeze

  def available_columns
    super + LICENSED_COLUMNS.flat_map { |feature, fields| account.feature_enabled?(feature) ? fields : [] }
  end

  def required_features
    super + LICENSED_COLUMNS.filter_map { |feature, fields| feature if columns.intersect?(fields) }
  end
end

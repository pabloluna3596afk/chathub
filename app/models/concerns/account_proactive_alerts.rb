module AccountProactiveAlerts
  extend ActiveSupport::Concern

  DEFAULTS = {
    'enabled' => false, 'whatsapp_window_minutes' => 120, 'unanswered_hours' => 2, 'escalate' => true,
    'start_hour' => 9, 'end_hour' => 18, 'working_days' => [1, 2, 3, 4, 5].freeze
  }.freeze
  SCHEMA = {
    'type' => 'object', 'additionalProperties' => false,
    'properties' => {
      'enabled' => { 'type' => 'boolean' }, 'escalate' => { 'type' => 'boolean' },
      'whatsapp_window_minutes' => { 'type' => 'integer', 'minimum' => 15, 'maximum' => 240 },
      'unanswered_hours' => { 'type' => 'integer', 'minimum' => 1, 'maximum' => 48 },
      'start_hour' => { 'type' => 'integer', 'minimum' => 0, 'maximum' => 23 },
      'end_hour' => { 'type' => 'integer', 'minimum' => 1, 'maximum' => 24 },
      'working_days' => { 'type' => 'array', 'minItems' => 1, 'maxItems' => 7, 'uniqueItems' => true,
                          'items' => { 'type' => 'integer', 'minimum' => 0, 'maximum' => 6 } }
    }
  }.freeze

  included do
    validate :validate_proactive_alerts
  end

  def self.valid_settings?(value)
    return false unless value.is_a?(Hash) && JSONSchemer.schema(SCHEMA).valid?(value)

    merged = DEFAULTS.merge(value)
    merged['start_hour'] < merged['end_hour']
  end

  def proactive_alert_settings
    DEFAULTS.merge(settings.fetch('proactive_alerts', {}))
  end

  private

  def validate_proactive_alerts
    return unless settings.key?('proactive_alerts')
    return if AccountProactiveAlerts.valid_settings?(settings['proactive_alerts'])

    errors.add(:settings, I18n.t('errors.account.proactive_alerts.invalid'))
  end
end

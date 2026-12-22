module InboxProactiveAlerts
  extend ActiveSupport::Concern

  DEFAULTS = { 'enabled' => false, 'unanswered_minutes' => 120, 'escalate' => true }.freeze
  WHATSAPP_DEFAULTS = { 'whatsapp_window_minutes' => 120 }.freeze
  SCHEMA = {
    'type' => 'object', 'additionalProperties' => false,
    'properties' => {
      'enabled' => { 'type' => 'boolean' }, 'escalate' => { 'type' => 'boolean' },
      'unanswered_minutes' => { 'type' => 'integer', 'enum' => [30, 60, 120, 240] },
      'whatsapp_window_minutes' => { 'type' => 'integer', 'enum' => [60, 120, 240] }
    }
  }.freeze

  included do
    validate :validate_proactive_alerts
  end

  def self.valid_settings?(value, whatsapp:)
    return false unless value.is_a?(Hash)

    properties = whatsapp ? SCHEMA['properties'] : SCHEMA['properties'].except('whatsapp_window_minutes')
    JSONSchemer.schema(SCHEMA.merge('properties' => properties)).valid?(value)
  end

  def proactive_alert_whatsapp?
    whatsapp? || (twilio? && channel.medium == 'whatsapp')
  end

  def proactive_alert_settings
    defaults = proactive_alert_whatsapp? ? DEFAULTS.merge(WHATSAPP_DEFAULTS) : DEFAULTS
    defaults.merge(proactive_alerts)
  end

  private

  def validate_proactive_alerts
    return if InboxProactiveAlerts.valid_settings?(proactive_alerts, whatsapp: proactive_alert_whatsapp?)

    errors.add(:proactive_alerts, I18n.t('errors.inbox.proactive_alerts.invalid'))
  end
end

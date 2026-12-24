module InboxProactiveAlerts
  extend ActiveSupport::Concern

  DEFAULTS = { 'enabled' => false, 'unanswered_minutes' => 120, 'escalate' => true }.freeze
  WHATSAPP_DEFAULTS = { 'whatsapp_window_minutes' => 120 }.freeze
  # Kept by the server: when each alert was switched on. Never accepted from nor sent to clients.
  ACTIVATION_KEYS = { 'enabled' => 'enabled_since', 'escalate' => 'escalate_since' }.freeze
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
    before_save :stamp_proactive_alert_activation, if: :will_save_change_to_proactive_alerts?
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
    defaults.merge(proactive_alerts.except(*ACTIVATION_KEYS.values))
  end

  # Conversations already waiting at this moment are left out of the alert.
  def proactive_alert_active_since(setting)
    proactive_alerts[ACTIVATION_KEYS.fetch(setting)]&.to_time
  end

  private

  def validate_proactive_alerts
    settings = proactive_alerts.is_a?(Hash) ? proactive_alerts.except(*ACTIVATION_KEYS.values) : proactive_alerts
    return if InboxProactiveAlerts.valid_settings?(settings, whatsapp: proactive_alert_whatsapp?)

    errors.add(:proactive_alerts, I18n.t('errors.inbox.proactive_alerts.invalid'))
  end

  def stamp_proactive_alert_activation
    previous = proactive_alerts_in_database || {}
    current = DEFAULTS.merge(proactive_alerts)
    before = DEFAULTS.merge(previous)
    stamps = ACTIVATION_KEYS.to_h do |setting, key|
      next [key, nil] unless current['enabled'] && current[setting]

      was_active = before['enabled'] && before[setting]
      [key, was_active ? previous[key] : Time.current.iso8601(6)]
    end
    self.proactive_alerts = proactive_alerts.except(*ACTIVATION_KEYS.values).merge(stamps.compact)
  end
end

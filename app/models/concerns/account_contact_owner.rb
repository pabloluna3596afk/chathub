module AccountContactOwner
  extend ActiveSupport::Concern

  SETTINGS_VALIDATORS = {
    'contact_owner_enabled' => ->(value) { [true, false].include?(value) },
    'contact_owner_auto_set' => ->(value) { [true, false].include?(value) },
    'contact_owner_offline_policy' => ->(value) { %w[normal reserve always].include?(value) },
    'contact_owner_reservation_minutes' => ->(value) { value.is_a?(Integer) && (1..1440).cover?(value) }
  }.freeze

  included do
    validate :validate_contact_owner_settings
  end

  def contact_owner_enabled?
    contact_owner_available? && settings.fetch('contact_owner_enabled', true)
  end

  def contact_owner_available?
    contact_owner_in_plan? && feature_enabled?('contact_owner')
  end

  def contact_owner_in_plan?
    plan.present? && plan.feature_keys.include?('contact_owner')
  end

  def contact_owner_auto_set?
    contact_owner_enabled? && settings.fetch('contact_owner_auto_set', true)
  end

  def contact_owner_offline_policy
    settings.fetch('contact_owner_offline_policy', 'normal')
  end

  def contact_owner_reservation_minutes
    settings.fetch('contact_owner_reservation_minutes', 5)
  end

  private

  def validate_contact_owner_settings
    SETTINGS_VALIDATORS.each do |key, valid|
      next unless settings.key?(key)
      next if valid.call(settings[key])

      errors.add(:settings, I18n.t('contact_owner.invalid_setting', key: key))
    end
  end
end

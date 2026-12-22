module ProactiveAlertNotification
  TYPES = %w[conversation_unanswered whatsapp_window_closing].freeze

  def proactive_alert?
    TYPES.include?(notification_type)
  end

  def proactive_alert_title
    key = notification_type == 'conversation_unanswered' && meta&.dig('level') == 2 ? 'conversation_unanswered_escalated' : notification_type
    options = { name: proactive_alert_contact_name, locale: proactive_alert_locale }
    options[:duration] = proactive_alert_duration unless notification_type == 'whatsapp_window_closing'
    I18n.t("notifications.notification_title.#{key}", **options)
  end

  def proactive_alert_locale
    user.ui_settings['locale'].presence || account.locale
  end

  private

  def proactive_alert_contact_name
    contact = conversation.contact
    contact.name.presence || contact.phone_number.presence || contact.email.presence ||
      I18n.t('notifications.proactive_alerts.contact', id: contact.id, locale: proactive_alert_locale)
  end

  def proactive_alert_duration
    minutes = meta.fetch('waiting_minutes') { meta.fetch('hours') * 60 }
    unit = minutes >= 60 ? 'hours' : 'minutes'
    count = minutes >= 60 ? minutes / 60 : minutes
    I18n.t("notifications.proactive_alerts.#{unit}", count: count, locale: proactive_alert_locale)
  end
end

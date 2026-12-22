module ProactiveAlertNotification
  TYPES = %w[conversation_unanswered whatsapp_window_closing].freeze

  def proactive_alert?
    TYPES.include?(notification_type)
  end

  def proactive_alert_title
    key = notification_type == 'conversation_unanswered' && meta&.dig('level') == 2 ? 'conversation_unanswered_escalated' : notification_type
    I18n.t("notifications.notification_title.#{key}", display_id: conversation.display_id, locale: proactive_alert_locale)
  end

  def proactive_alert_locale
    user.ui_settings['locale'].presence || account.locale
  end
end

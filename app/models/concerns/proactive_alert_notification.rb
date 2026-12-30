module ProactiveAlertNotification
  TYPES = %w[conversation_unanswered whatsapp_window_closing internal_task_due].freeze

  def proactive_alert?
    TYPES.include?(notification_type)
  end

  def recipient_authorized?
    return self.class.recipient_authorized?(conversation: conversation, user: user) unless internal_task_due?

    membership = account.account_users.find_by(user_id: user_id)
    return false unless membership
    return false unless secondary_actor

    InternalTaskPolicy.new({ user: user, account: account, account_user: membership }, secondary_actor).show?
  end

  alias proactive_alert_recipient_authorized? recipient_authorized?

  def proactive_alert_title
    return I18n.t('notifications.notification_title.internal_task_due', locale: proactive_alert_locale) if internal_task_due?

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

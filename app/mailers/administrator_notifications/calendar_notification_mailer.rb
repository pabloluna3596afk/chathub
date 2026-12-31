class AdministratorNotifications::CalendarNotificationMailer < AdministratorNotifications::BaseMailer
  def external_declined(notice)
    return unless smtp_config_set_or_development?
    return unless notice.answer == 'decline' && notice.current?

    account = notice.calendar_resource.account
    content = Calendar::ExternalNotices::Templates.text('declined_note', account, **notice.snapshot.fetch('values').symbolize_keys)
    subject = Calendar::ExternalNotices::Templates.text('declined_subject', account)
    mail(to: account.administrators.pluck(:email), subject: subject, body: content, content_type: 'text/plain')
  end
end

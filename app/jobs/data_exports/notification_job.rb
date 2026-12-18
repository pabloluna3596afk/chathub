class DataExports::NotificationJob < ApplicationJob
  queue_as :low

  def self.enqueue_pending
    return unless ENV.fetch('SMTP_ADDRESS', nil).present? || Rails.env.development?

    DataExport.where(status: :completed, notification_sent_at: nil, artifacts_expired_at: nil,
                     completed_at: DataExport::FILE_RETENTION.ago..).find_each do |export|
      perform_later(export) if export.requester_authorized?
    end
  end

  def perform(export)
    export.with_lock do
      next unless export.downloadable? && export.notification_sent_at.nil? && export.requester_authorized?

      mailer = AdministratorNotifications::AccountNotificationMailer.with(account: export.account)
      url = "#{ENV.fetch('FRONTEND_URL')}/app/accounts/#{export.account_id}/settings/data/exports/#{export.id}"
      notification = if export.data_type == 'contacts'
                       mailer.contact_export_complete(url, export.initiated_by.email)
                     else
                       mailer.conversation_export_complete(url, export.initiated_by.email)
                     end
      delivered = notification.deliver_now
      export.update!(notification_sent_at: Time.current) if delivered.is_a?(Mail::Message) && delivered.perform_deliveries
    end
  end
end

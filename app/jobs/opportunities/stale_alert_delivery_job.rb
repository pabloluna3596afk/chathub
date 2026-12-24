class Opportunities::StaleAlertDeliveryJob < ApplicationJob
  queue_as :default

  def perform(notification)
    return unless notification.opportunity_stale_accessible?

    Notification::PushNotificationService.new(notification: notification).perform
  end
end

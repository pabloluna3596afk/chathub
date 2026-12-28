class Calendar::ExternalNoticeDeliveryJob < ApplicationJob
  queue_as :low

  def perform(id)
    Calendar::ExternalNotices::Delivery.new(CalendarExternalNotice.find(id)).perform
  end
end

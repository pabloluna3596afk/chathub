class Messages::AudioReservationRecoveryJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    return unless ChatwootApp.enterprise?

    reservations = AiUsageReservation.where(bucket: :internal, released_at: nil)
                                     .where(created_at: ..Messages::AudioRequestService::STALE_AFTER.ago)
    Attachment.where("meta ->> 'audio_reservation_id' IN (?)", reservations.select(:reservation_id)).find_each do |attachment|
      Messages::AudioTranscriptionService.new(attachment).recover_reservation
    end
  end
end

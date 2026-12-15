class ContactOwners::ReservationJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform(conversation_id, token)
    conversation = Conversation.find_by(id: conversation_id)
    ContactOwners::RoutingService.new(conversation).recover(token) if conversation
  end
end

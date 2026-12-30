class Contacts::BroadcastJob < ApplicationJob
  queue_as :critical

  def perform(event_name, account_id, contact_id)
    contact = Contact.find_by(account_id: account_id, id: contact_id)
    return unless contact&.account

    ActionCableBroadcastJob.perform_now(Contacts::AudienceService.tokens(contact), event_name,
                                        contact.push_event_data.merge(account_id: account_id))
  end
end

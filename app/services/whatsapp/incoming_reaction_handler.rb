module Whatsapp::IncomingReactionHandler
  private

  def process_reaction
    payload = messages_data.first
    return if payload.dig(:reaction, :message_id).blank?

    target = inbox.messages.find_by(source_id: payload.dig(:reaction, :message_id))
    return if target.blank? || target.deleted

    contact_params = @processed_params.fetch(:contacts, []).first || {}
    identifiers = outgoing_echo ? outgoing_message_source_ids(payload) : incoming_message_source_ids(contact_params)
    return unless identifiers.include?(target.conversation.contact_inbox.source_id)

    Whatsapp::ReactionService.new(target).receive(payload, outgoing_echo: outgoing_echo)
  end

  def process_reaction_status(status)
    target = inbox.messages.where("(content_attributes #>> '{}')::jsonb -> 'whatsapp_reactions' -> 'business' ->> 'source_id' = ?", status[:id]).first
    return false unless target

    @message = target
    Whatsapp::ReactionService.new(target).process_status(status)
    true
  end
end

# Tells the open dashboards that the proposal of a chat changed. It goes through the app's own dispatcher, so it reaches
# the same people as a conversation update (the inbox members and the administrators) by the same ActionCable path; no
# other listener (automations, webhooks) knows this event, so it triggers nothing else.
module LabelLearning::Broadcast
  EVENT = 'conversation.label_suggestion_changed'.freeze

  module_function

  def call(conversation)
    payload = LabelLearning::SuggestionPayload.for(conversation)
    Rails.configuration.dispatcher.dispatch(EVENT, Time.zone.now, conversation: conversation, label_suggestion: payload)
  end
end

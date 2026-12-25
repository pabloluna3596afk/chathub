# What a conversation carries to the screen: the one proposal that is on show right now, or nil. The server decides
# everything here: the mode, whether the chat is still open and unlabelled, the label still exists and, in "only ready"
# mode, the label is still ready. The screen never works any of that out.
module LabelLearning::SuggestionPayload
  module_function

  def for(conversation)
    return unless on_show?(conversation)

    suggestion = conversation.label_learning_suggestion
    return unless suggestion&.pending? && suggestion.label_id && still_valid?(conversation.account, suggestion.label_id)

    { label_id: suggestion.label_id, confidence: suggestion.confidence&.round(2) }
  end

  def on_show?(conversation)
    conversation.account.label_suggestions_on? && conversation.open? && conversation.cached_label_list_array.blank?
  end

  # The label still exists and, in "only ready" mode, is still ready.
  def still_valid?(account, label_id)
    return false if account.label_suggestion_mode == 'ready' && ready_label_ids(account).exclude?(label_id)

    account.labels.any? { |label| label.id == label_id }
  end

  def ready_label_ids(account)
    Rails.cache.fetch("label_learning:ready:#{account.id}", expires_in: LabelLearning::Rules::READY_CACHE_TTL) do
      LabelLearning::StatsService.new(account).call[:labels].select { |row| row[:status] == :ready }.pluck(:label_id)
    end
  end
end

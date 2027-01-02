# A reply that says the team will confirm or contact the customer, when no handoff happened, is a promise nobody keeps: the chat
# would stay with the assistant and the team would never hear of it. The text is checked by pattern (es/en, no extra AI call)
# and, when it promises, the real handoff tool runs in that same turn with a reason that summarizes the request.
module Captain::Assistant::PromiseHandoff
  # Future tenses only (the text is compared without accents): «confirmará», «se pondrán en contacto», «will contact you».
  FUTURE_ES = '(?:confirmar|contactar|llamar|escribir|avisar|comunicar)(?:a|an|e|emos)|pondr(?:a|an|emos) en contacto'.freeze
  FUTURE_EN = "(?:will|'ll|going to) (?:confirm|contact|call|reach out|get back|follow up|text|email|write)".freeze
  PROMISE = /\b(?:#{FUTURE_ES})\b|\b#{FUTURE_EN}\b/
  REASON_CATEGORY = 'unsupported_request'.freeze
  MAX_REQUEST_CHARS = 500

  private

  # Returns true when the promise was turned into a completed handoff.
  def hand_off_for_promise(structured_response, message_history)
    return false unless promise_without_handoff?(structured_response)

    context = @last_run_result.context
    tool_context = Agents::ToolContext.new(run_context: Agents::RunContext.new(context))
    Captain::Tools::HandoffTool.for_assistant(@assistant).execute(
      tool_context, reason: promise_reason(message_history), reason_category: REASON_CATEGORY, basis: 'team_must_confirm_collected_request',
                    customer_reply: kept_answer(structured_response)
    )
    return false unless context.dig(:state, :captain_v2_handoff_tool_completed)

    @handoff_tool_called = true
    @handoff_tool_completed = true
    structured_response['handoff_tool_called'] = true
    true
  end

  def promise_without_handoff?(structured_response)
    return false if @conversation.blank? || @source.present? || @handoff_tool_called || @last_run_result.context.blank?

    I18n.transliterate(structured_response['response'].to_s.downcase).match?(PROMISE)
  end

  # The rest of the reply still reaches the customer (a price, a condition); only the promise is replaced by the handoff notice.
  def kept_answer(structured_response)
    sentences = structured_response['response'].to_s.split(/(?<=[.!?])\s+|\n+/).compact_blank
    sentences.reject { |sentence| sentence.match?(/[?¿]/) || I18n.transliterate(sentence.downcase).match?(PROMISE) }.join(' ').presence
  end

  def promise_reason(message_history)
    users = message_history.select { |message| message[:role].to_s == 'user' }
    asked = users.last(3).map { |message| extract_text_from_content(message[:content]).to_s }
    I18n.t('captain.notes.promise_handoff_reason', locale: @assistant.account.locale, request: asked.join(' / ').squish.truncate(MAX_REQUEST_CHARS))
  end
end

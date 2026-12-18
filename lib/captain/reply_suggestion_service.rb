class Captain::ReplySuggestionService < Captain::BaseTaskService
  CANNED_RESPONSES_CHARACTER_LIMIT = 50_000
  CANNED_RESPONSES_BATCH_SIZE = 50

  pattr_initialize [:account!, :conversation_display_id!, :user!]

  def perform
    response = make_api_call(
      feature: 'editor',
      messages: [
        { role: 'system', content: system_prompt },
        { role: 'user', content: formatted_conversation }
      ],
      schema: Captain::AgentReplySchema
    )
    return response if response[:message].blank?

    finalize_agent_draft(response)
  end

  private

  def system_prompt
    template = prompt_from_file('agent_reply')
    render_liquid_template(template, prompt_variables)
  end

  def prompt_variables
    variables = {
      'channel_type' => conversation.inbox.channel_type,
      'agent_name' => user.name,
      'agent_signature' => user.message_signature.presence,
      'formatting_rule' => Captain::ChannelFormatting.rule_for(conversation.inbox)
    }
    variables.merge(
      'business_name' => account.name,
      'agent_language' => agent_language,
      'saved_replies' => saved_replies
    )
  end

  def agent_language
    code = user.ui_settings&.dig('locale').presence || account.locale
    language = ISO_639.find(code.to_s.split('_').first)&.english_name
    language ? language.split(';').first : 'English'
  end

  def render_liquid_template(template_content, variables = {})
    Liquid::Template.parse(template_content).render(variables)
  end

  def formatted_conversation
    transcript = LlmFormatter::ConversationLlmFormatter.new(conversation).format(
      token_limit: TOKEN_LIMIT,
      include_timestamps: true,
      exclude_failed_messages: true
    )
    "<conversation>\n#{transcript}\n</conversation>"
  end

  def saved_replies
    entries = []
    character_count = 0

    canned_response_batches.each do |batch|
      batch.each do |short_code, content|
        entry = "- #{short_code}: #{content}"
        return finish_saved_replies(entries, cut: true) if character_count + entry.length > CANNED_RESPONSES_CHARACTER_LIMIT

        entries << entry
        character_count += entry.length
      end
    end

    finish_saved_replies(entries, cut: false)
  end

  def canned_response_batches
    Enumerator.new do |batches|
      scope = visible_canned_responses.order(updated_at: :desc, id: :desc).limit(CANNED_RESPONSES_BATCH_SIZE)
      offset = 0
      loop do
        batch = scope.offset(offset).pluck(:short_code, :content)
        batches << batch
        break if batch.size < CANNED_RESPONSES_BATCH_SIZE

        offset += CANNED_RESPONSES_BATCH_SIZE
      end
    end
  end

  def visible_canned_responses
    CannedResponse.usable_for(user, account: account)
  end

  def finish_saved_replies(entries, cut:)
    log_saved_replies_cut(entries.size) if cut
    entries.join("\n").presence
  end

  def log_saved_replies_cut(included_count)
    total_count = visible_canned_responses.count
    Rails.logger.info(
      "[CAPTAIN][ReplySuggestion] Account #{account.id}: #{included_count} of #{total_count} canned responses fit in " \
      "#{CANNED_RESPONSES_CHARACTER_LIMIT} characters, the rest were left out"
    )
  end

  def finalize_agent_draft(response)
    answer = response[:message]
    reply = answer['reply'].to_s.strip
    note = answer['note_for_agent'].to_s.strip
    return { message: '', no_reply_reason: note } if answer['reply_needed'] == false || reply.blank?

    response[:follow_up_context][:last_response] = reply if response[:follow_up_context]
    result = response.merge(message: reply)
    result[:note_for_agent] = note if note.present?
    result
  end

  def instrumentation_metadata
    super.merge(prompt: 'agent_reply')
  end

  def event_name
    'reply_suggestion'
  end

  def use_account_openai_hook?
    true
  end
end

Captain::ReplySuggestionService.prepend_mod_with('Captain::ReplySuggestionService')

# Says whether a support task can really run on one account today, from the same conditions the code checks
# when it runs (plan gates, assistant settings, the OpenAI integration). The Support tasks screen lists only
# tasks that apply, plus any task that already spent this month so the rows still add up to the bag.
class Captain::SupportTaskRules
  # Tasks that need nothing but the plan gate 'captain_tasks' (Llm::Entitlement, bucket internal).
  TASKS_GATE = %i[assistant_summary conversation_summary rewrite_message reply_suggestion follow_up].freeze

  def initialize(account)
    @account = account
  end

  def applies?(group)
    return tasks_gate? if TASKS_GATE.include?(group)

    respond_to?("#{group}?", true) ? send("#{group}?") : false
  end

  # Documents are also read again on their own when auto-sync is part of the plan and the assistant has it on
  # (Captain::Documents::ScheduleSyncsJob); a page that changed rebuilds its FAQs and spends.
  def description_key(group)
    group == :document_faq_generation && document_auto_sync? ? :document_faq_generation_auto : group
  end

  def control_override(group)
    group == :document_faq_generation && document_auto_sync? ? { control: :assistant_settings } : {}
  end

  # Audios: Captain transcribes the ones it answers, with the same price, if some assistant answers an inbox.
  def extras(group)
    group == :audio_transcription ? { captain: assistants.any? } : {}
  end

  private

  attr_reader :account

  def document_auto_sync?
    account.feature_enabled?('captain_document_auto_sync')
  end

  def tasks_gate?
    account.feature_enabled?('captain_tasks')
  end

  # Only the v1 answer flow calls it (Captain::Conversation::V1ActionClassifier), with its own account flag.
  def action_classification?
    tasks_gate? && account.feature_enabled?('captain_v1_action_classifier') && !account.feature_enabled?('captain_integration_v2')
  end

  # Needs captain_integration and captain_tasks (Messages::AudioTranscriptionService#availability).
  def audio_transcription?
    account.feature_enabled?('captain_integration') && tasks_gate?
  end

  # Runs when a conversation is resolved, only if an assistant answering an inbox has Memories on
  # (CaptainListener#conversation_resolved).
  def contact_notes?
    assistants.any? { |assistant| assistant.config['feature_memory'].present? }
  end

  # Same listener, with Conversation FAQs on (Captain::Llm::ConversationFaqJob).
  def conversation_faq?
    assistants.any? { |assistant| assistant.config['feature_faq'].present? }
  end

  # The evaluation (which spends) only runs with the plan gate and an assistant whose closing mode is
  # 'evaluated' (Captain::InboxPendingConversationsResolutionJob#evaluate_conversation_completion?).
  def conversation_completion?
    tasks_gate? && assistants.any?(&:evaluate_inactive_conversations_before_resolving?)
  end

  # Starts when someone adds a document, so it needs the Captain documents screen.
  def document_faq_generation?
    account.feature_enabled?('captain_integration')
  end

  # Runs on opening a chat only with the plan gate, the plan's own_ai_key feature (without it the saved key is
  # not used and the integration card is hidden) and the OpenAI integration's own label switch
  # (MessagesView#fetchSuggestions and useLabelSuggestions.js).
  def label_suggestion?
    tasks_gate? && account.feature_enabled?('own_ai_key') &&
      ActiveModel::Type::Boolean.new.cast(openai_hook&.settings.to_h['label_suggestion']) == true
  end

  def openai_hook
    account.hooks.where(app_id: 'openai').order(:id).first
  end

  def assistants
    @assistants ||= account.captain_assistants.joins(:captain_inboxes).distinct.to_a
  end
end

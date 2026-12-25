class Captain::UsageBreakdownBuilder
  include Captain::UsageBreakdownRows

  FEATURE_GROUPS = {
    'assistant_action_classifier' => :action_classification,
    'assistant_false_promise_detector' => :action_classification,
    'assistant_migration_instruction_auditor' => :assistant_migration,
    'assistant_migration_instruction_classifier' => :assistant_migration,
    'article_translation' => :article_translation,
    'article_writer' => :article_generation,
    'assistant' => :assistant,
    'assistant_playground' => :assistant_playground,
    'article_search_terms' => :help_center_article_generation,
    'audio_review' => :audio_transcription,
    'audio_transcription' => :audio_transcription,
    'captain.conversation_completion' => :conversation_completion,
    'captain_assistant_overview_summary' => :assistant_summary,
    'captain_overview_summary' => :assistant_summary,
    'captain_reply' => :captain_reply,
    'contact_attributes' => :contact_attributes,
    'contact_notes' => :contact_notes,
    'content_evaluator' => :content_evaluation,
    'conversation_faq' => :conversation_faq,
    'conversation_faq_match' => :conversation_faq,
    'copilot' => :copilot,
    'copilot_reply' => :copilot_reply,
    'copilot_reply_suggestion' => :copilot_reply,
    'copilot_workflows' => :copilot,
    'copilot_review' => :copilot,
    'copilot_screening' => :copilot,
    'csat_utility_analysis' => :csat_analysis,
    'document_faq_generation' => :document_faq_generation,
    'embedding' => :embeddings,
    'faq_generation' => :document_faq_generation,
    'faq_generator' => :document_faq_generation,
    'follow_up' => :follow_up,
    'help_center_article_generation' => :help_center_article_generation,
    'help_center_curation' => :help_center_curation,
    'help_center_query_translation' => :help_center_query_translation,
    'improve' => :rewrite_message,
    'label_suggestion' => :label_suggestion,
    'language_detection' => :language_detection,
    'message_translation' => :message_translation,
    'onboarding_content_generation' => :onboarding_content_generation,
    'paginated_faq_generation' => :document_faq_generation,
    'professional' => :rewrite_message,
    'casual' => :rewrite_message,
    'friendly' => :rewrite_message,
    'confident' => :rewrite_message,
    'straightforward' => :rewrite_message,
    'fix_spelling_grammar' => :rewrite_message,
    'reply_suggestion' => :reply_suggestion,
    'summary' => :conversation_summary,
    'summarize' => :conversation_summary,
    'translate_query' => :translate_query,
    'website_analyzer' => :website_analysis,
    'widget_tagline' => :widget_tagline
  }.freeze
  BUCKETS = Llm::UsageFeatureBuckets::FEATURE_BUCKETS.values.uniq.map(&:to_s).freeze

  # How each group shows up on the "Support tasks" screen.
  #   auto       runs on its own            on_request  runs when someone presses a button
  #   other      listed only if it spent    hidden      costs nothing, never listed
  # control tells the screen where the setting lives: nil (always on / always available),
  # audio_mode (account setting audio_transcription_mode) or assistant_settings (per assistant).
  SUPPORT_TASKS = {
    action_classification: { mode: :auto, row: :captain_internal },
    assistant_summary: { mode: :auto, row: :captain_internal },
    contact_attributes: { mode: :auto, control: :assistant_settings },
    contact_notes: { mode: :auto, control: :assistant_settings, row: :contact_attributes },
    conversation_completion: { mode: :auto, control: :assistant_settings },
    conversation_faq: { mode: :auto, control: :assistant_settings },
    document_faq_generation: { mode: :on_request },
    audio_transcription: { mode: :on_request, control: :audio_mode },
    conversation_summary: { mode: :on_request }, rewrite_message: { mode: :on_request },
    label_suggestion: { mode: :auto, control: :integration },
    reply_suggestion: { mode: :on_request }, follow_up: { mode: :on_request, row: :conversation_summary },
    embeddings: { mode: :hidden },
    assistant_migration: { mode: :other }, article_translation: { mode: :other }, article_generation: { mode: :other },
    assistant: { mode: :other }, assistant_playground: { mode: :other }, captain_reply: { mode: :other },
    content_evaluation: { mode: :other }, copilot: { mode: :other }, copilot_reply: { mode: :other },
    csat_analysis: { mode: :other }, help_center_article_generation: { mode: :other },
    help_center_curation: { mode: :other }, help_center_query_translation: { mode: :other },
    language_detection: { mode: :other }, message_translation: { mode: :other },
    onboarding_content_generation: { mode: :other }, translate_query: { mode: :other },
    website_analysis: { mode: :other }, widget_tagline: { mode: :other }
  }.freeze
  LISTED_MODES = %i[auto on_request].freeze

  # Which usage group each model function in config/llm.yml ends up in.
  LLM_FEATURE_GROUPS = {
    'conversation_completion' => :conversation_completion, 'editor' => :rewrite_message, 'assistant' => :assistant,
    'copilot' => :copilot, 'copilot_workflows' => :copilot, 'label_suggestion' => :label_suggestion,
    'document_faq_generation' => :document_faq_generation, 'conversation_faq_generation' => :conversation_faq,
    'conversation_faq_matching' => :conversation_faq, 'pdf_faq_generation' => :document_faq_generation,
    'help_center_article_generation' => :help_center_article_generation,
    'article_search_terms' => :help_center_article_generation,
    'onboarding_content_generation' => :onboarding_content_generation,
    'help_center_query_translation' => :help_center_query_translation,
    'message_translation' => :message_translation, 'language_detection' => :language_detection,
    'audio_transcription' => :audio_transcription, 'help_center_search' => :embeddings
  }.freeze

  def initialize(account:, period:, bucket: nil, include_idle: false)
    @account = account
    @period = period
    @bucket = bucket&.to_s
    @include_idle = include_idle
  end

  def build
    return empty_result unless period

    rows = event_rows
    buckets = build_buckets(rows)
    { period_start: period.period_start, period_end: period.period_end, buckets: buckets }
  end

  private

  attr_reader :account, :period, :bucket, :include_idle

  def rules
    @rules ||= Captain::SupportTaskRules.new(account)
  end

  def event_rows
    events = AiUsageEvent.where(account_id: account.id, status: 'ok', created_at: period.period_start...period.period_end)
    events = events.where(bucket: bucket) if bucket
    events.pluck(:bucket, :feature, :usage_group_id, :units, :created_at)
  end

  def build_buckets(rows)
    buckets = BUCKETS.index_with { [] }
    grouped_events(rows).each do |(event_bucket, feature_group, _group_id), group_events|
      buckets[event_bucket] << operation_summary(feature_group, group_events)
    end
    buckets.transform_values! { |features| summarize_features(features) }
    add_idle_tasks(buckets) if include_idle
    bucket ? buckets.slice(bucket) : buckets
  end

  def grouped_events(rows)
    rows.group_by do |event_bucket, feature, group_id, _units, _created_at|
      [event_bucket, FEATURE_GROUPS.fetch(feature), group_id]
    end
  end

  def operation_summary(feature_group, events)
    { feature: feature_group, units: events.pluck(3).max, last_used_at: events.pluck(4).max }
  end

  def summarize_features(features)
    grouped_features = features.group_by { |feature| feature[:feature] }
    summaries = grouped_features.map do |feature_group, operations|
      feature_summary(feature_group, operations)
    end
    summaries.sort_by { |feature| [-feature[:units], -feature[:operations], feature[:feature]] }
  end

  def feature_summary(feature_group, operations)
    task_summary(feature_group).merge(
      operations: operations.size,
      units: operations.sum { |operation| operation[:units] },
      last_used_at: operations.pluck(:last_used_at).max
    )
  end

  def task_summary(feature_group)
    task = SUPPORT_TASKS.fetch(feature_group)
    name = I18n.t("captain.usage_breakdown.features.#{feature_group}")
    {
      feature: feature_group, name: name, mode: task[:mode], control: task[:control],
      title: I18n.t("captain.usage_breakdown.tasks.#{feature_group}.title", default: name),
      description: I18n.t("captain.usage_breakdown.tasks.#{rules.description_key(feature_group)}.description", default: nil)
    }.merge(rules.control_override(feature_group), rules.extras(feature_group))
  end

  # The screen lists every automatic or on-request task, even one that has not run yet this period.
  def add_idle_tasks(buckets)
    buckets.each do |bucket_name, features|
      known = features.pluck(:feature)
      idle = idle_groups(bucket_name).select { |group| rules.applies?(group) } - known
      features.concat(idle.map { |group| task_summary(group).merge(operations: 0, units: 0, last_used_at: nil) })
      features.reject! { |feature| feature[:mode] == :hidden }
      features.replace(merge_rows(features))
    end
  end

  def idle_groups(bucket_name)
    Llm::UsageFeatureBuckets::FEATURE_BUCKETS.filter_map do |feature, feature_bucket|
      group = FEATURE_GROUPS.fetch(feature)
      group if feature_bucket.to_s == bucket_name && LISTED_MODES.include?(SUPPORT_TASKS.fetch(group)[:mode])
    end.uniq
  end

  def empty_result
    selected_buckets = bucket ? [bucket] : BUCKETS
    buckets = selected_buckets.index_with { [] }
    add_idle_tasks(buckets) if include_idle
    { period_start: nil, period_end: nil, buckets: buckets }
  end
end

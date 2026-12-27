class Labels::ContactCopyAudit
  LABEL_EQUALITY_OPERATORS = %w[equal_to not_equal_to].freeze

  def initialize(account)
    @account = account
    @titles = account.contacts.joins(:labels).distinct.pluck('tags.name')
    @label_ids = account.labels.where(title: @titles).pluck(:id)
  end

  def perform
    {
      account_id: @account.id,
      contact_labels: @titles.length,
      **configuration_sources.transform_values { |configs| counts(configs) },
      automation_contact_condition_switch_candidates: @account.automation_rules.pluck(:conditions).count do |conditions|
        conditions.any? do |condition|
          condition['attribute_key'] == 'labels' &&
            (label_presence_condition?(condition) ||
             (LABEL_EQUALITY_OPERATORS.include?(condition['filter_operator']) && Array(condition['values']).intersect?(@titles)))
        end
      end,
      captain: captain_counts,
      suggestions: suggestion_counts
    }
  end

  private

  def configuration_sources
    {
      automations: @account.automation_rules.pluck(:conditions, :actions),
      macros: @account.macros.pluck(:actions),
      flows: @account.flows.pluck(:graph, :exit_policy),
      business_rules: Array(@account.business_rules),
      notices: @account.inboxes.pluck(:proactive_alerts, :csat_config),
      folders: @account.custom_filters.conversation.pluck(:query),
      reports: @account.custom_filters.report.pluck(:query) + @account.saved_report_panels.pluck(:filters, :widgets)
    }
  end

  # These are candidates, not provenance: existing taggings do not record whether a label was copied.
  def counts(configurations, manual_review: false)
    {
      total: configurations.length,
      potentially_affected: configurations.count { |config| references_contact_label?(config) || label_presence_condition?(config) },
      explicit_label_writers: configurations.count { |config| label_writer?(config) },
      manual_review: manual_review ? configurations.length : 0
    }
  end

  def references_contact_label?(value)
    configuration_any?(value) do |node|
      @titles.include?(node) || (node.is_a?(Hash) && node.slice('label_id', 'label_ids').values.flatten.intersect?(@label_ids))
    end
  end

  def label_presence_condition?(value)
    configuration_any?(value) do |node|
      node.is_a?(Hash) && ((node['attribute_key'] == 'labels' && %w[is_present is_not_present].include?(node['filter_operator'])) ||
        %w[tag label].include?(node['group']))
    end
  end

  def label_writer?(value)
    configuration_any?(value) { |node| node.is_a?(Hash) && node['action_name'] == 'add_label' }
  end

  def configuration_any?(value, &)
    return true if yield(value)

    case value
    when Hash then value.values.any? { |child| configuration_any?(child, &) }
    when Array then value.any? { |child| configuration_any?(child, &) }
    else false
    end
  end

  def captain_counts
    return counts([]) unless defined?(Captain::Assistant)

    assistants = Captain::Assistant.where(account_id: @account.id)
    configurations = assistants.pluck(:config, :description, :response_guidelines, :guardrails)
    configurations += Captain::Scenario.where(assistant_id: assistants.select(:id)).pluck(:instruction)
    counts(configurations, manual_review: true)
  end

  def suggestion_counts
    result = { mode: @account.settings.fetch('label_suggestion_mode', 'off'), overlapping_examples: 0 }
    return result unless defined?(LabelLearning::Example) && @label_ids.any?

    result[:overlapping_examples] = LabelLearning::Example.where(account_id: @account.id)
                                                          .where('label_ids && ARRAY[?]::integer[]', @label_ids).count
    result
  end
end

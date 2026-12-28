class Labels::UpdateService
  LABEL_ACTIONS = %w[add_label remove_label].freeze
  LABEL_ATTRIBUTES = %w[labels contact_labels].freeze

  pattr_initialize [:new_label_title!, :old_label_title!, :account_id!]

  def perform
    update_automation_rules
    update_macros
    update_flows
    retag(account.conversations.tagged_with(old_label_title))
    retag(account.contacts.tagged_with(old_label_title))
    update_custom_filters
  end

  private

  def retag(records)
    records.find_each do |record|
      record.label_list.remove(old_label_title)
      record.label_list.add(new_label_title)
      record.save!
    end
  end

  def update_automation_rules
    rewrite_references(account.automation_rules) do |rule|
      conditions = rename_conditions(rule.conditions)
      actions = rename_actions(rule.actions)
      next if conditions == rule.conditions && actions == rule.actions

      { conditions: conditions, actions: actions }
    end
  end

  def update_macros
    rewrite_references(account.macros) do |macro|
      actions = rename_actions(macro.actions)
      { actions: actions } if actions != macro.actions
    end
  end

  def update_custom_filters
    changed = Hash.new { |hash, type| hash[type] = Set.new }
    track_change = ->(filter) { changed[filter.filter_type] << filter.user_id unless filter.report? }

    rewrite_references(account.custom_filters, after_save: track_change) { |filter| custom_filter_changes(filter) }

    changed.each do |type, user_ids|
      members = account.users.where(id: user_ids.to_a).pluck(:pubsub_token)
      ActionCableBroadcastJob.perform_later(members, 'custom_filters.updated', { account_id: account.id, filter_type: type })
    end
  end

  def update_flows
    rewrite_references(account.flows) do |flow|
      graph = rename_flow_graph(flow.graph)
      exit_policy = flow.exit_policy.transform_values do |policy|
        policy['label'] == old_label_title ? policy.merge('label' => new_label_title) : policy
      end
      { graph: graph, exit_policy: exit_policy } if graph != flow.graph || exit_policy != flow.exit_policy
    end
  end

  def rename_flow_graph(graph)
    graph = graph.deep_dup
    graph.fetch('nodes', []).each do |node|
      next unless node['type'] == 'actions'

      actions = node.dig('data', 'actions')
      node['data']['actions'] = rename_actions(actions) if actions
    end
    graph
  end

  def custom_filter_changes(filter)
    query = filter.query.dup
    return unless query.is_a?(Hash)

    query['payload'] = rename_conditions(query['payload']) if query['payload'].is_a?(Array)
    query['labels'] = rename_values(query['labels']) if query.key?('labels')
    { query: query } if query != filter.query
  end

  def rewrite_references(records, after_save: nil)
    records.find_each do |candidate|
      next unless yield(candidate)

      records.transaction do
        record = records.lock.find_by(id: candidate.id)
        next unless record

        changes = yield(record)
        next unless changes

        save_references(record, changes)
        after_save&.call(record)
      end
    end
  end

  def save_references(record, changes)
    return record.update!(changes) unless record.is_a?(AutomationRule)

    # A rule edit would cancel queued executions and revalidate unrelated template actions.
    record.update_columns(changes.merge(updated_at: Time.current)) # rubocop:disable Rails/SkipsModelValidations
  end

  def rename_conditions(conditions)
    conditions.map do |condition|
      next condition unless condition.is_a?(Hash) && LABEL_ATTRIBUTES.include?(condition['attribute_key']) && condition.key?('values')

      condition.merge('values' => rename_values(condition['values']))
    end
  end

  def rename_actions(actions)
    actions.map do |action|
      next action unless LABEL_ACTIONS.include?(action['action_name']) && action.key?('action_params')

      action.merge('action_params' => rename_values(action['action_params']))
    end
  end

  def rename_values(values)
    return values unless values.is_a?(Array)

    values.map { |value| value == old_label_title ? new_label_title : value }
  end

  def account
    @account ||= Account.find(account_id)
  end
end

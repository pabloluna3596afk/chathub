class AutomationRuleListener < BaseListener
  def contact_updated(event)
    return if performed_by_automation?(event)

    contact = event.data[:contact]
    current_account_rules('contact_updated', contact.account).each do |rule|
      AutomationRules::ContactUpdatedService.new(rule, contact, event.data[:changed_attributes]).perform
    end
  end

  def conversation_updated(event)
    process_conversation_event(event, 'conversation_updated')
  end

  def conversation_created(event)
    process_conversation_event(event, 'conversation_created')
  end

  def conversation_opened(event)
    process_conversation_event(event, 'conversation_opened')
  end

  def conversation_resolved(event)
    process_conversation_event(event, 'conversation_resolved')
  end

  def message_created(event)
    message = event.data[:message]

    return if ignore_message_created_event?(event)

    account = message.try(:account)
    changed_attributes = event.data[:changed_attributes]

    # While a conversation flow is active, the flow engine owns inbound replies.
    return if message.conversation&.in_flow?

    return unless rule_present?('message_created', account)

    rules = current_account_rules('message_created', account)

    rules.each do |rule|
      conditions_match = ::AutomationRules::ConditionsFilterService.new(
        rule, message.conversation, { message: message, changed_attributes: changed_attributes }
      ).perform
      execute_rule(rule, account, message.conversation, message: message) if conditions_match.present?
    end
  end

  def opportunity_stage_changed(event)
    return unless eligible_opportunity_stage_event?(event)

    account = event.data[:account]
    conversation = event.data[:conversation]

    current_account_rules('opportunity_stage_changed', account).each do |rule|
      next if rule.execution_delay.present?

      conditions_match = ::AutomationRules::ConditionsFilterService.new(rule, conversation).perform
      execute_rule(rule, account, conversation) if conditions_match.present?
    end
  end

  private

  def eligible_opportunity_stage_event?(event)
    account = event.data[:account]
    return false unless account&.feature_enabled?('sales_pipeline')

    account.pipeline_stages.exists?(kind: 'open') && !performed_by_automation?(event) && opportunity_conversation?(event)
  end

  def opportunity_conversation?(event)
    conversation = event.data[:conversation]
    conversation && conversation.account_id == event.data[:account].id && conversation.contact_id == event.data[:opportunity]&.contact_id
  end

  def process_conversation_event(event, event_name)
    return if performed_by_automation?(event)

    auto_reply_skip_events = %w[conversation_created conversation_opened]
    return if auto_reply_skip_events.include?(event_name) && ignore_auto_reply_event?(event)

    conversation = event.data[:conversation]
    account = conversation.account
    changed_attributes = event.data[:changed_attributes]

    rules = conversation_rules(event_name, account)
    return if rules.blank?

    rules.each do |rule|
      conditions_match = ::AutomationRules::ConditionsFilterService.new(
        rule, conversation, { changed_attributes: changed_attributes }
      ).perform
      execute_rule(rule, account, conversation) if conditions_match.present?
    end
  end

  # A delayed conversation rule reads as "the conversation has been in this status for N minutes",
  # so a conversation created in that status must arm it too. Creation never dispatches
  # CONVERSATION_UPDATED, and both paths key the episode on the same status_changed_at, so a later
  # update arming the same episode is deduped by the unique index.
  def conversation_rules(event_name, account)
    rules = current_account_rules(event_name, account)
    return rules unless event_name == 'conversation_created'

    rules.or(current_account_rules('conversation_updated', account).where.not(execution_delay: nil))
  end

  # Delayed rules record a pending execution instead of acting; the sweep re-checks and
  # runs them at due time. Flag off means no arming and no immediate fallback — a delayed
  # message silently becoming instant is worse than skipping.
  def execute_rule(rule, account, conversation, message: nil)
    if rule.execution_delay.present?
      return unless account.feature_enabled?('delayed_automations')

      AutomationRulePendingExecution.schedule(rule: rule, conversation: conversation, message: message)
    else
      ::AutomationRules::ActionService.new(rule, account, conversation).perform
    end
  end

  def rule_present?(event_name, account)
    return if account.blank?

    current_account_rules(event_name, account).any?
  end

  def current_account_rules(event_name, account)
    return AutomationRule.none if event_name.to_s == 'time_triggered'

    AutomationRule.in_execution_order.where(
      event_name: event_name,
      account_id: account.id,
      active: true
    )
  end

  def performed_by_automation?(event)
    event.data[:performed_by].present? && event.data[:performed_by].instance_of?(AutomationRule)
  end

  def ignore_auto_reply_event?(event)
    conversation = event.data[:conversation]
    conversation.additional_attributes['auto_reply'].present?
  end

  def ignore_message_created_event?(event)
    message = event.data[:message]
    return true if message.content_attributes['automation_rule_id'].present?

    performed_by_automation?(event) || message.activity? || message.auto_reply_email?
  end
end

class OpportunityListener < BaseListener
  def conversation_created(event)
    conversation = event.data.fetch(:conversation)
    return unless enabled?(conversation.account)

    Opportunities::AutoCreateService.new(conversation: conversation).perform
  rescue StandardError => e
    report_failure(e, conversation&.account)
  end

  alias conversation_opened conversation_created

  def message_created(event)
    message = event.data.fetch(:message)
    return unless enabled?(message.account)

    if customer_message?(message)
      Opportunities::AutoCreateService.new(conversation: message.conversation, message: message).perform
      enrich_source(message.conversation)
    elsif first_reply?(message, event.data[:performed_by])
      advance_first_reply(message)
    end
    broadcast_movement(message)
  rescue StandardError => e
    report_failure(e, message&.account)
  end

  private

  def customer_message?(message)
    message.incoming? && !message.private? && message.sender_type == 'Contact'
  end

  def report_failure(error, account)
    raise error if Rails.env.test?

    ChatwootExceptionTracker.new(error, account: account).capture_exception
  end

  def broadcast_movement(message)
    message.account.opportunities.where(conversation_id: message.conversation_id).find_each do |opportunity|
      Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_UPDATED, Time.current,
                                              opportunity: opportunity, account: message.account)
    end
  end

  def enabled?(account)
    account.feature_enabled?('sales_pipeline') && account.pipeline_stages.exists?
  end

  def first_reply?(message, performed_by)
    return false unless message.outgoing? && !message.private? && %w[User Captain::Assistant].include?(message.sender_type)
    return false if performed_by.is_a?(AutomationRule) || message.additional_attributes['campaign_id'].present?

    !automated_reply?(message.content_attributes)
  end

  def automated_reply?(attributes)
    attributes['external_echo'] || attributes['automation_rule_id'].present? || attributes['flow_run_id'].present? ||
      %w[automation flow].include?(attributes.dig('message_source', 'type'))
  end

  def advance_first_reply(message)
    opportunity = message.account.opportunities.open.find_by(contact_id: message.conversation.contact_id)
    return unless opportunity

    stage = message.account.pipeline_stages.find_by!(system_key: 'in_conversation')
    actor = message.sender_type == 'User' ? 'system' : 'captain'
    Opportunities::MoveService.new(opportunity: opportunity, stage: stage, reason: 'first_reply', actor_type: actor).perform
  end

  def enrich_source(conversation)
    opportunity = conversation.account.opportunities.open.find_by(contact_id: conversation.contact_id, conversation_id: conversation.id)
    return unless opportunity

    changed = opportunity.with_lock do
      next false unless opportunity.source == 'organic' && opportunity.status == 'open'

      source, details = Opportunities::SourceResolver.new(conversation: conversation).perform
      next false unless source == 'ad'

      opportunity.update!(source: source, source_details: details)
      true
    end
    return unless changed

    ActiveRecord.after_all_transactions_commit do
      Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_UPDATED, Time.current,
                                              opportunity: opportunity, account: opportunity.account)
    end
  end
end

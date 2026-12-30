class Opportunities::CreateService
  pattr_initialize [:account!, :contact!, :user, :attributes!, :source, :source_details, :actor_type, :automation_rule_id]

  def perform
    raise ActiveRecord::RecordNotFound unless contact.account_id == account.id

    capture_actor!
    opportunity = create_locked_opportunity
    ActiveRecord.after_all_transactions_commit do
      Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_CREATED, Time.zone.now,
                                              opportunity: opportunity, account: account)
      create_activity(opportunity)
    end
    opportunity
  rescue ActiveRecord::RecordNotUnique
    existing = account.opportunities.open.find_by(contact_id: contact.id)
    raise CustomExceptions::OpenOpportunityExists, existing.id if existing

    raise
  end

  private

  def record_change(opportunity, from, to, reason)
    opportunity.stage_changes.create!(account: account, from_stage: from, from_stage_name: from&.name,
                                      to_stage: to, to_stage_name: to.name, actor_type: @history_actor, user: user,
                                      automation_rule_id: @history_rule_id, reason: reason, metadata: {})
  end

  def create_locked_opportunity
    Opportunity.transaction do
      Opportunity.transaction(requires_new: true) do
        contact.with_lock do
          stage = selected_stage
          opportunity = account.opportunities.create!(creation_attributes(stage))
          record_change(opportunity, nil, stage, 'created')
          opportunity
        end
      end
    end
  end

  def selected_stage
    stage_id = attributes[:pipeline_stage_id]
    return account.pipeline_stages.where(kind: 'open').find(stage_id) if stage_id.present?

    account.pipeline_stages.find_by!(system_key: 'new')
  end

  def creation_attributes(stage)
    conversation = attributes[:conversation]
    attributes.except(:pipeline_stage_id, :conversation).merge(
      contact: contact, conversation: conversation, inbox_id: conversation&.inbox_id,
      pipeline_stage: stage, status: 'open', source: source || 'manual', source_details: source_details || {}, stage_entered_at: Time.current
    )
  end

  def resolved_actor_type
    return 'user' if user
    return 'automation' if Current.executed_by.is_a?(AutomationRule)
    return 'captain' if Current.executed_by.present?

    'system'
  end

  def validate_actor!
    raise ArgumentError, 'invalid_actor' unless OpportunityStageChange::ACTOR_TYPES.include?(@history_actor)
    raise ArgumentError, 'user_required' if @history_actor == 'user' && !user
  end

  def capture_actor!
    @history_actor = actor_type.presence || resolved_actor_type
    validate_actor!
    return unless @history_actor == 'automation'

    @history_rule_id = automation_rule_id || (Current.executed_by.id if Current.executed_by.is_a?(AutomationRule))
    account.automation_rules.find(@history_rule_id)
  end

  def create_activity(opportunity)
    return unless opportunity.conversation

    Opportunities::ActivityMessage.new(conversation: opportunity.conversation, key: 'created', user: user,
                                       values: { stage: opportunity.pipeline_stage.name }).enqueue
  end
end

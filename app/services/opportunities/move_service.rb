class Opportunities::MoveService
  STAGE_KINDS_BY_REASON = {
    'manual' => 'open', 'drag' => 'open', 'won' => 'won', 'lost' => 'lost', 'reopened' => 'open',
    'first_reply' => 'open', 'appointment' => 'open', 'automation' => 'open'
  }.freeze

  pattr_initialize [:opportunity!, :stage!, :actor_type, :user, :reason!, :attributes, :automation_rule_id, :forward_only]

  def perform
    return opportunity if %w[first_reply appointment].include?(reason) && !automatic_moves_enabled?

    capture_actor!
    change = move_locked
    opportunity_id = opportunity.id
    account = opportunity.account
    ActiveRecord.after_all_transactions_commit do
      publish_change(change, opportunity_id, account) if change
    end
    opportunity
  rescue ActiveRecord::RecordNotUnique
    existing = Opportunity.open.find_by(account_id: opportunity.account_id, contact_id: opportunity.contact_id)
    raise CustomExceptions::OpenOpportunityExists, existing.id if existing

    raise
  end

  private

  def automatic_moves_enabled?
    account = opportunity.account.reload
    account.feature_enabled?('sales_pipeline') && account.pipeline_stages.exists?
  end

  def reason_status
    return stage.kind if reason == 'stage_deleted' && PipelineStage::KINDS.include?(stage.kind)

    STAGE_KINDS_BY_REASON.fetch(reason) { raise ArgumentError, 'invalid_reason' }
  end

  def move_locked
    Opportunity.transaction do
      Opportunity.transaction(requires_new: true) do
        opportunity.with_lock do
          stage.reload
          validate_stage_and_reason!
          next if skip_automatic_move?

          validate_transition!
          unchanged_open_stage? ? nil : persist_transition
        end
      end
    end
  end

  def persist_transition
    previous_stage = opportunity.pipeline_stage
    previous_entered_at = opportunity.stage_entered_at
    update_opportunity
    record_change(previous_stage, previous_entered_at)
  end

  def validate_transition!
    validate_open_state!
    reject_existing_open_opportunity!
  end

  def validate_stage_and_reason!
    raise ActiveRecord::RecordNotFound unless stage.account_id == opportunity.account_id
    raise ArgumentError, 'invalid_reason' unless %w[manual drag won lost reopened stage_deleted first_reply appointment automation].include?(reason)
    raise ArgumentError, 'invalid_stage_kind' unless stage.kind == reason_status
  end

  def validate_open_state!
    invalid_state = (opportunity.status == 'open' && reason == 'reopened') ||
                    (opportunity.status != 'open' && %w[reopened stage_deleted].exclude?(reason))
    raise ArgumentError, 'opportunity_closed' if invalid_state
  end

  def reject_existing_open_opportunity!
    existing = Opportunity.open.where(account_id: opportunity.account_id, contact_id: opportunity.contact_id)
                          .where.not(id: opportunity.id).first
    raise CustomExceptions::OpenOpportunityExists, existing.id if stage.kind == 'open' && existing
  end

  def unchanged_open_stage?
    opportunity.pipeline_stage_id == stage.id && opportunity.status == 'open' && %w[manual drag first_reply appointment automation].include?(reason)
  end

  def skip_automatic_move?
    automatic = forward_only || %w[first_reply appointment].include?(reason)
    return false unless automatic
    return true unless opportunity.status == 'open'
    return true if reason == 'first_reply' && opportunity.pipeline_stage.system_key != 'new'

    stage.position <= opportunity.pipeline_stage.position
  end

  def update_opportunity
    closed_at = stage.kind == 'open' ? nil : Time.current
    updates = attributes.to_h.merge(pipeline_stage: stage, status: stage.kind,
                                    stage_entered_at: Time.current, closed_at: closed_at)
    if reason == 'reopened'
      updates[:lost_reason] = nil
      updates[:lost_note] = nil
    end
    opportunity.update!(updates)
  end

  def record_change(previous, previous_entered_at)
    opportunity.stage_changes.create!(account_id: opportunity.account_id, from_stage: previous,
                                      from_stage_name: previous.name, to_stage: stage, to_stage_name: stage.name,
                                      actor_type: @history_actor, user: user,
                                      automation_rule_id: @history_rule_id, reason: reason,
                                      seconds_in_previous_stage: [(Time.current - previous_entered_at).to_i, 0].max,
                                      metadata: {})
  end

  def publish_change(change, opportunity_id, account)
    committed_opportunity = Opportunity.find_by(id: opportunity_id)
    return unless committed_opportunity

    Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_UPDATED, Time.zone.now,
                                            opportunity: committed_opportunity, account: account)
    create_activity(change, committed_opportunity)
    publish_stage_changed(change, committed_opportunity)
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
    @performed_by = Current.executed_by
    @history_actor = actor_type.presence || resolved_actor_type
    validate_actor!
    return unless @history_actor == 'automation'

    @history_rule_id = automation_rule_id || (@performed_by.id if @performed_by.is_a?(AutomationRule))
    opportunity.account.automation_rules.find(@history_rule_id)
  end

  def publish_stage_changed(change, committed_opportunity)
    return if @history_actor == 'automation' || @performed_by.is_a?(AutomationRule)
    return unless committed_opportunity.account.feature_enabled?('sales_pipeline')

    conversation = committed_opportunity.conversation
    return unless conversation && conversation.account_id == committed_opportunity.account_id &&
                  conversation.contact_id == committed_opportunity.contact_id

    Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_STAGE_CHANGED, Time.current,
                                            conversation: conversation, account: committed_opportunity.account, opportunity: committed_opportunity,
                                            stage_change_id: change.id, from_stage_id: change.from_stage_id, to_stage_id: change.to_stage_id,
                                            performed_by: @performed_by)
  end

  def create_activity(change, committed_opportunity)
    return unless committed_opportunity.conversation

    Opportunities::ActivityMessage.new(
      conversation: committed_opportunity.conversation, key: activity_key, user: user,
      values: { from: change.from_stage_name, to: change.to_stage_name, reason: committed_opportunity.lost_reason&.name }
    ).enqueue
  end

  def activity_key
    return 'won' if reason == 'won'
    return 'lost' if reason == 'lost'
    return 'reopened' if reason == 'reopened'
    return 'moved_by_user' if @history_actor == 'user'

    'moved_auto'
  end
end

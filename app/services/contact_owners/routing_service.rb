class ContactOwners::RoutingService
  def initialize(conversation)
    @conversation = conversation
  end

  # Creation precedes the first channel message. Defer only owner-enabled queues until
  # that message identifies inbound versus a human's outbound conversation.
  def prepare_created
    return unless enabled? && @conversation.open? && @conversation.assignee_id.nil? && !bot_controlled?
    return if @conversation.campaign_id.present?
    return unless @conversation.contact.assigned_agent_id

    write_state('awaiting_input')
  end

  def incoming
    return unless enabled?

    @conversation.reload.with_lock do
      return unless incoming_episode?

      @conversation.assignee = nil if reopening?
      @conversation.status = :open
      apply_decision
      save_conversation
      @conversation.dispatch_conversation_updated_event if routing_state == 'reserved'
      resume_normal unless protected?
    end
  end

  def handoff
    return false unless enabled?
    return true if %w[reserved assigned].include?(routing_state)

    apply_decision
    protected?
  end

  def outgoing(human: false)
    return unless human

    @conversation.reload.with_lock do
      row = @conversation.contact_owner_routing
      return if human && finish_human_wait(row)
      return unless row&.state == 'awaiting_input'

      write_state('normal')
      resume_normal
    end
  end

  def protected?
    return false unless enabled?

    %w[awaiting_input reserved assigned].include?(routing_state)
  end

  def automatic_assignment_blocked?
    (Current.contact_owner_automation || Current.executed_by.is_a?(AutomationRule)) && protected?
  end

  def recover(token)
    @conversation.reload.with_lock do
      row = @conversation.contact_owner_routing
      return unless row&.state == 'reserved' && row.token == token

      recover_reservation(row)
    end
  end

  private

  def enabled?
    @conversation.account.contact_owner_enabled?
  end

  def bot_controlled?
    @conversation.ai_assignee_type.present? || @conversation.assignee_agent_bot_id.present? || @conversation.in_flow?
  end

  def reopening?
    @conversation.resolved? || @conversation.snoozed?
  end

  def incoming_episode?
    return false unless enabled? && human_queue?

    state = routing_state
    return false if state == 'manual'
    return true if reopening?

    @conversation.assignee_id.nil? && (state.nil? || state == 'awaiting_input')
  end

  def routing_state
    @conversation.contact_owner_routing&.state
  end

  def human_queue?
    !@conversation.pending? && !bot_controlled?
  end

  def finish_human_wait(row)
    return false unless enabled? && [nil, 'reserved'].include?(row&.state)

    write_state('manual')
    @conversation.dispatch_conversation_updated_event
    true
  end

  def apply_decision
    decision = ContactOwners::Resolver.new(@conversation).perform
    case decision.kind
    when :assign
      @conversation.assignee = decision.owner
      write_state('assigned', owner_id: decision.owner.id)
    when :reserve
      @conversation.assignee = nil
      expires_at = Time.current + @conversation.account.settings.fetch('contact_owner_reservation_minutes', 5).minutes
      row = write_state('reserved', owner_id: decision.owner.id, expires_at: expires_at)
      ContactOwners::ReservationJob.set(wait_until: expires_at).perform_later(@conversation.id, row.token)
    else
      write_state('normal')
    end
  end

  def recover_reservation(row)
    resolver = ContactOwners::Resolver.new(@conversation)
    owner = resolver.eligible_owner if enabled?
    return release(row) unless valid_reservation?(row, owner)

    if resolver.online?(owner)
      @conversation.assignee = owner
      row.update!(state: 'assigned', expires_at: nil)
      save_conversation
    elsif row.expires_at <= Time.current
      release(row)
    end
  end

  def valid_reservation?(row, owner)
    @conversation.open? && @conversation.assignee_id.nil? && !bot_controlled? &&
      row.inbox_id == @conversation.inbox_id && owner&.id == row.owner_id
  end

  def release(row)
    row.update!(state: 'normal', expires_at: nil)
    resume_normal if @conversation.open? && @conversation.assignee_id.nil? && !bot_controlled?
    @conversation.dispatch_conversation_updated_event
  end

  def write_state(state, **attributes)
    row = @conversation.contact_owner_routing || @conversation.build_contact_owner_routing
    row.update!({ token: SecureRandom.uuid, inbox_id: @conversation.inbox_id, state: state, owner_id: nil, expires_at: nil }.merge(attributes))
    row
  end

  def save_conversation
    @conversation.contact_owner_routing_write = true
    @conversation.save!
  ensure
    @conversation.contact_owner_routing_write = false
  end

  def resume_normal
    return unless @conversation.inbox.enable_auto_assignment?
    return if @conversation.team && !@conversation.team.allow_auto_assign?

    if @conversation.inbox.auto_assignment_v2_enabled?
      inbox_id = @conversation.inbox_id
      ActiveRecord.after_all_transactions_commit { AutoAssignment::AssignmentJob.enqueue_for_inbox(inbox_id) }
    else
      ids = @conversation.inbox.member_ids_with_assignment_capacity
      ids &= @conversation.team.members.ids if @conversation.team
      AutoAssignment::AgentAssignmentService.new(conversation: @conversation, allowed_agent_ids: ids).perform
    end
  end
end

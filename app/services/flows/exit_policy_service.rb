class Flows::ExitPolicyService
  def initialize(run:, event:, reason: nil, agent_user: nil)
    @run = run
    @event = event.to_s
    @reason = reason
    @agent_user = agent_user
    @conversation = run.conversation
    @policy = run.flow.resolved_exit_policy(@event).with_indifferent_access
  end

  def perform
    return unless @run.active? || @event == 'on_human_break'

    @captain_routing = Captain::HandoffRouter.new(conversation: @conversation, assistant: @conversation.ai_assignee).plan if captain_handoff?

    terminal_state = case @event
                     when 'on_complete' then :completed
                     when 'on_handoff', 'on_human_break' then :handed_off
                     when 'on_cancel' then :cancelled
                     else :failed
                     end

    @run.update!(
      state: terminal_state,
      ended_at: Time.current,
      ended_reason: @reason.presence || @event
    )

    FlowEvent.create!(
      flow_run: @run,
      event_type: 'exited',
      node_id: @run.current_node_id,
      data: { event: @event, reason: @reason, policy: @policy },
      created_at: Time.current
    )

    note = Flows::HandoffService.new(run: @run, policy: @policy).perform if ActiveModel::Type::Boolean.new.cast(@policy[:private_note]) != false &&
                                                                            %w[on_handoff on_fail on_human_break].include?(@event)

    apply_conversation_policy(note)
    Flows::StateSyncService.new(run: @run).perform
  end

  private

  def apply_conversation_policy(note)
    if apply_status! == false
      open_for_humans!
      return
    end

    apply_assignee! unless @captain_routing&.team || @captain_routing&.assignee
    apply_label!
    maybe_bot_handoff!&.append_to(note)
  end

  def apply_status!
    status = @policy[:status].to_s
    case status
    when 'open'
      open_for_humans!
    when 'pending' then @conversation.pending!
    when 'resolved' then Conversations::Closure.perform(@conversation)
    end
  end

  def open_for_humans!
    @conversation.reload.with_lock do
      @preserve_human_assignment = @event == 'on_human_break' || @conversation.assignee_id.present?
      if @preserve_human_assignment
        @conversation.open!
      elsif @conversation.pending?
        @conversation.bot_handoff!(**human_handoff_options)
      else
        open_unassigned_for_humans!
      end
      @human_handoff_applied = true
    end
  end

  def human_handoff_options
    options = { routing: @captain_routing }
    if @captain_routing&.team.nil? && @policy[:assignee_mode].to_s == 'team'
      options[:team] = @conversation.account.teams.find_by(id: @policy[:team_id])
    end
    options
  end

  def open_unassigned_for_humans!
    team = human_handoff_options[:team]
    @conversation.team = team if team
    @conversation.ai_assignee = nil
    ContactOwners::RoutingService.new(@conversation).handoff
    @conversation.contact_owner_routing_write = true
    @conversation.open!
  ensure
    @conversation.contact_owner_routing_write = false
  end

  def apply_assignee!
    return if @preserve_human_assignment
    return if @event != 'on_human_break' && ContactOwners::RoutingService.new(@conversation).protected?

    mode = @policy[:assignee_mode].to_s
    actions = ActionService.new(@conversation)

    case mode
    when 'keep', 'none', ''
      nil
    when 'unassigned'
      actions.remove_assigned_agent([])
      actions.remove_assigned_team([])
    when 'pending'
      # status already set; clear human assignee for bot pending queue
      actions.remove_assigned_agent([])
    when 'team'
      team_id = @policy[:team_id]
      actions.assign_team([team_id]) if team_id.present?
    when 'agent'
      agent_id = @policy[:agent_id]
      actions.assign_agent([agent_id]) if agent_id.present?
    when 'contact_owner'
      apply_contact_owner!
    end
  end

  def apply_contact_owner!
    return if @event == 'on_human_break'
    return unless @conversation.account.contact_owner_enabled?

    @conversation.reload.with_lock do
      ContactOwners::RoutingService.new(@conversation).handoff
      @conversation.contact_owner_routing_write = true
      @conversation.save!
    ensure
      @conversation.contact_owner_routing_write = false
    end
  end

  def apply_label!
    label = @policy[:label].to_s.strip
    return if label.blank?

    ActionService.new(@conversation).add_label([label])
  end

  def maybe_bot_handoff!
    return @captain_routing if @captain_routing
    return if @human_handoff_applied
    return unless @policy[:status].to_s == 'open'
    return unless %w[on_handoff on_fail].include?(@event)

    @conversation.bot_handoff!(routing: @captain_routing)
    @captain_routing
  end

  def captain_handoff?
    @policy[:status].to_s == 'open' && %w[on_handoff on_fail].include?(@event) &&
      @conversation.pending? && @conversation.ai_assignee_type == 'Captain::Assistant'
  end
end

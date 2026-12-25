# Where a conversation Captain took part in sits in the Captain view. One value per conversation, so the list, the
# tabs and the live updates all agree:
#   'now'      Captain is attending it
#   'waiting'  Captain handed it over and nobody has taken it (the red mark)
#   'taken'    a person has it and it is not resolved: assigned, wrote to the customer, or Captain handed it over
#   'closed'   the same, but already resolved (leaves "Passed", stays in "All"; a reopened one is 'taken' again)
#   'finished' resolved with no person involved
#   'other'    Captain took part but none of the above (e.g. left open without a person)
# nil when Captain never took part. It reads only what every account has (assignment, handoff mark and messages),
# never conversation_outcomes, which exist only with captain_integration_v2.
module Conversations::CaptainPhase
  PHASES = %w[now waiting taken closed finished other].freeze

  # Whether a person has it (true) and whether it is resolved (true), to the phase.
  AFTER_CAPTAIN = { [true, true] => 'closed', [true, false] => 'taken', [false, true] => 'finished', [false, false] => 'other' }.freeze

  # `involved` and `human` may be callables, so a single conversation only pays for what it needs.
  def self.resolve(conversation, involved:, human:)
    return 'now' if conversation.captain_attended?
    return unless value(involved)
    return 'waiting' if conversation.captain_escalated?

    AFTER_CAPTAIN.fetch([handed_over?(conversation, human), conversation.resolved?])
  end

  def self.handed_over?(conversation, human)
    conversation.assignee_id.present? || conversation.captain_handed_off_at.present? || value(human)
  end
  private_class_method :handed_over?

  def self.value(flag)
    flag.respond_to?(:call) ? flag.call : flag
  end
  private_class_method :value
end

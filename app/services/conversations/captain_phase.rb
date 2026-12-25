# Where a conversation Captain took part in sits in the Captain view. One value per conversation, so the list, the
# tabs and the live updates all agree:
#   'now'      Captain is attending it
#   'waiting'  Captain handed it over and nobody has taken it (the red mark)
#   'taken'    a person is in it: assigned, wrote to the customer, or Captain handed it over
#   'finished' resolved with no person involved
#   'other'    Captain took part but none of the above (e.g. left open without a person)
# nil when Captain never took part. It reads only what every account has (assignment, handoff mark and messages),
# never conversation_outcomes, which exist only with captain_integration_v2.
module Conversations::CaptainPhase
  PHASES = %w[now waiting taken finished other].freeze

  # `involved` and `human` may be callables, so a single conversation only pays for what it needs.
  def self.resolve(conversation, involved:, human:)
    return 'now' if conversation.captain_attended?
    return unless value(involved)
    return 'waiting' if conversation.captain_escalated?
    return 'taken' if conversation.assignee_id.present? || conversation.captain_handed_off_at.present? || value(human)

    conversation.resolved? ? 'finished' : 'other'
  end

  def self.value(flag)
    flag.respond_to?(:call) ? flag.call : flag
  end
  private_class_method :value
end

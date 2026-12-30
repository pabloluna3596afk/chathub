# ConversationPolicy for a list of people already known to belong to the inbox or the team of the conversation.
# The participants are read once, so checking everyone adds no queries.
class Opportunities::AudiencePolicy < ConversationPolicy
  def initialize(user_context, record, participant_ids:)
    super(user_context, record)
    @participant_ids = participant_ids
  end

  private

  def inbox_access?
    true
  end

  def participant?
    @participant_ids.include?(user.id)
  end
end

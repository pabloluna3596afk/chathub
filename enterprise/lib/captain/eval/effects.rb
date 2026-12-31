# Lo que de verdad quedó hecho al terminar un intento, leído de la base y de las llamadas a servicios externos (no de lo que
# Captain dijo). Los casos comparan estos hechos, que valen igual con el modelo simulado y con el real.
class Captain::Eval::Effects
  def initialize(conversation:, externals:, agenda: nil)
    @conversation = conversation
    @externals = externals
    @agenda = agenda
  end

  def to_h
    base.merge(@agenda ? @agenda.effects(@conversation, @externals.google_calls) : {})
  end

  private

  def base
    { 'meta_calls' => @externals.meta_calls, 'template_sent' => sent('template'), 'flow_sent' => sent('interactive:flow'),
      'public_messages' => public_messages.size, 'nudges' => public_messages.count { |message| nudge?(message) },
      'status' => @conversation&.status, 'team' => @conversation&.team&.name,
      'ai_assigned' => @conversation&.ai_assignee.present?, 'human_assigned' => @conversation&.assignee_id.present?,
      'reengagement' => reengagement('status'),
      'reengagement_reason' => reengagement('reason') }
  end

  def sent(kind) = @externals.meta_kinds.count(kind)

  def public_messages
    @public_messages ||= @conversation ? @conversation.messages.where(message_type: :outgoing, private: false).to_a : []
  end

  def nudge?(message) = message.content_attributes.to_h['captain_followup'] == 'nudge'

  def reengagement(field)
    @conversation&.additional_attributes.to_h.dig('captain_followup', 'reengagement', field)
  end
end

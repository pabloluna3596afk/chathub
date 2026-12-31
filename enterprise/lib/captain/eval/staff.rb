# El equipo humano del laboratorio: un agente de la bandeja, el equipo «Caja» (facturación) para el traspaso por equipo y
# el historial de un cliente cuya conversación anterior ya estaba resuelta y asignada a una persona.
class Captain::Eval::Staff
  TEAM = 'caja'.freeze

  def initialize(business)
    @business = business
  end

  def account = @business.account

  # Traspaso por equipo (la IA elige entre los equipos elegibles) solo cuando el caso lo pide; si no, el ajuste de fábrica.
  def configure(setup)
    assistant = @business.assistant
    config = assistant.config.except('handoff_routing')
    if setup&.dig('team')
      team
      config = config.merge('handoff_routing' => { 'new' => { 'mode' => 'ai_team' }, 'reopened' => { 'mode' => 'ai_team' } })
    end
    assistant.update!(config: config)
  end

  # Un cliente que ya escribió antes: su conversación quedó resuelta, con una persona asignada.
  def seed_history(phone)
    contact = Contact.create!(account: account, name: 'Cliente de laboratorio', phone_number: "+#{phone}")
    contact_inbox = ContactInbox.create!(contact: contact, inbox: @business.inbox, source_id: phone)
    conversation = Conversation.create!(account: account, inbox: @business.inbox, contact: contact, contact_inbox: contact_inbox,
                                        status: :resolved, assignee: agent)
    conversation.messages.create!(account: account, inbox: @business.inbox, message_type: :incoming, content: 'Gracias, ya quedó resuelto.',
                                  sender: contact)
    # Un mensaje del cliente reabriría la conversación: se deja resuelta después, como quedó al cerrarla la persona.
    conversation.update_columns(status: Conversation.statuses.fetch(:resolved)) # rubocop:disable Rails/SkipsModelValidations
    conversation
  end

  def agent
    @agent ||= User.from_email("agente-#{account.id}@example.test") || create_agent
  end

  def team
    @team ||= account.teams.find_by(name: TEAM) || create_team
  end

  private

  def create_agent
    user = User.create!(name: 'Agente de laboratorio', email: "agente-#{account.id}@example.test", password: 'Laboratorio-123456',
                        confirmed_at: Time.current)
    AccountUser.create!(account: account, user: user, role: :agent)
    InboxMember.create!(inbox: @business.inbox, user: user)
    user
  end

  def create_team
    created = account.teams.create!(name: TEAM, description: 'Facturación, cobros, pagos y comprobantes', allow_auto_assign: true)
    TeamMember.create!(team: created, user: agent)
    created
  end
end

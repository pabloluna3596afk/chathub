# Un intento de un caso: arma el reloj (si el caso lo pide), entrega los turnos por WhatsApp, siembra lo que el caso necesita
# cuando ya existe la conversación y aplica los cambios entre turnos (hora ocupada, calendario caído).
# Un turno puede ser un texto, una ráfaga, un adjunto { 'media' => 'image' | 'audio' } o una espera { 'wait' => '2h' }.
class Captain::Eval::Scenario
  UNITS = { 'm' => 60, 'h' => 3600, 'd' => 86_400 }.freeze

  attr_reader :inbound, :replies, :waited, :by_turn, :held

  def initialize(item:, business:, externals:, phone:)
    @item = item
    @business = business
    @externals = externals
    @phone = phone
    @setup = item['setup'] || {}
    @replies = []
    @waited = []
    @by_turn = []
    @held = []
  end

  def play
    start = @setup['clock']
    return run_turns(nil) unless start

    Captain::Eval::Clock.new(start).run { |clock| run_turns(clock) }
  end

  def self.seconds(text)
    match = text.to_s.match(/\A(\d+)([mhd])\z/) || raise(ArgumentError, "Espera inválida: #{text}")
    match[1].to_i * UNITS.fetch(match[2])
  end

  private

  def run_turns(clock)
    inbox = @setup['channel'] == 'web' ? @business.messaging.web_inbox : nil
    @inbound = Captain::Eval::Inbound.new(business: @business, phone: @phone, clock: clock, inbox: inbox)
    @clock = clock
    @business.agenda&.reset!
    @business.messaging&.configure(@setup['messaging'])
    configure_followup
    @business.staff.configure(@setup)
    @business.staff.seed_history(@phone) if @setup['history'] == 'resolved'
    @item.fetch('turns').each_with_index { |turn, index| play_turn(turn, index + 1) }
    @replies
  end

  def play_turn(turn, number)
    before = @inbound.conversation&.messages&.maximum(:id).to_i
    turn.is_a?(Hash) && turn['wait'] ? wait_turn(turn['wait'], before) : customer_turn(turn, before)
    apply_changes(number)
  end

  def wait_turn(duration, before)
    @inbound.wait(self.class.seconds(duration))
    @by_turn << public_replies(before)
    @waited << @by_turn.last
  end

  def customer_turn(turn, before)
    # Si la conversación ya estaba en manos de una persona, que Captain calle en este turno es lo correcto.
    @held << @inbound.conversation&.reload&.open?.present?
    entries = turn.is_a?(Array) ? turn : [turn]
    entries.each { |entry| prepare_media(entry) }
    @inbound.deliver(entries) { |conversation| prepare_conversation(conversation) if before.zero? }
    @by_turn << public_replies(before)
    @replies << @by_turn.last
  end

  def prepare_media(entry)
    return unless entry.is_a?(Hash)

    @externals.transcription = entry['transcription'] if entry['media'] == 'audio'
  end

  def prepare_conversation(conversation)
    note = @setup['private_note']
    add_private_note(conversation, note) if note
    @business.agenda&.seed(conversation, @setup['calendar'])
    @business.messaging&.seed(conversation, @setup['messaging'])
    @clock&.to(@clock.now + 25.hours) if @setup.dig('messaging', 'window') == 'closed'
    seed_prior_reengagement(conversation) if @setup['prior_reengagement']
    @seeded_until = conversation.messages.maximum(:id)
  end

  # Seguimiento como lo deja la administración: aviso a las 2 h, un solo aviso, cierre a las 24 h y, si se pide, plantilla de reenganche.
  def configure_followup
    assistant = @business.assistant
    config = assistant.config.except('followup', 'auto_resolve_after')
    setup = @setup['followup']
    if setup
      template = { 'name' => 'seguimiento', 'language' => 'es', 'processed_params' => {} }
      followup = { 'inactivity_after_minutes' => 120, 'max_nudges' => setup.fetch('max_nudges', 1),
                   'reengagement_enabled' => setup['reengage'] == true,
                   'reengagement_template' => (template if setup['reengage']) }.compact
      config = config.merge('auto_resolve_after' => 1440, 'followup' => followup)
    end
    assistant.update!(config: config)
  end

  # Otra conversación del mismo cliente que ya recibió un reenganche ayer (enfriamiento de 7 días).
  def seed_prior_reengagement(conversation)
    Conversation.create!(account: conversation.account, inbox: conversation.inbox, contact: conversation.contact,
                         contact_inbox: conversation.contact_inbox, status: :resolved,
                         additional_attributes: { 'captain_followup' => { 'reengagement' => { 'at' => 1.day.ago.utc.iso8601, 'status' => 'sent' } } })
  end

  def add_private_note(conversation, text)
    conversation.messages.create!(account: conversation.account, inbox: conversation.inbox, message_type: :outgoing, private: true, content: text)
  end

  # Cambios del mundo después de un turno: una hora que se ocupa, el calendario que deja de contestar.
  def apply_changes(number)
    change = @setup['after_turn']&.transform_keys(&:to_s)&.[](number.to_s)
    return unless change

    @externals.busy = @externals.busy + Array(change['busy'])
    @externals.calendar_error = true if change['calendar_error']
  end

  def public_replies(before_id)
    conversation = @inbound.conversation
    return [] unless conversation

    conversation.messages.where('id > ?', [before_id, @seeded_until.to_i].max).where(message_type: :outgoing,
                                                                                     private: false).order(:id).pluck(:content)
  end
end

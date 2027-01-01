# Negocios ficticios para la evaluación: cada uno con su cuenta, su bandeja de WhatsApp (Meta simulado) y su
# asistente conectado, como en un cliente real. Todo se crea en la base de pruebas; ningún dato es real.
class Captain::Eval::Laboratory
  Business = Struct.new(:vertical, :account, :assistant, :inbox, :agenda, :messaging, :staff, keyword_init: true)

  FAKE_PHONE_BASE = 593_990_000_000
  attr_reader :businesses

  def initialize
    @businesses = {}
  end

  # Un negocio por vertical; el de «nuevo» nace sin conocimiento ni descripción propia, como una cuenta recién creada.
  def business_for(vertical)
    key = vertical.fetch('vertical')
    @businesses[key] ||= build(vertical, @businesses.size + 1)
  end

  # Aplica los ajustes propios de un caso (conocimiento o reglas extra) y los quita al terminar.
  def with_setup(business, setup)
    return yield if setup.blank?

    assistant = business.assistant
    guidelines = assistant.response_guidelines.to_a.dup
    before = Captain::AssistantResponse.where(assistant_id: assistant.id).pluck(:id)
    restore_appointments = switch_appointments_off(business) if setup['appointments'] == 'off'
    load_knowledge(assistant, setup.fetch('extra_knowledge', []))
    assistant.update!(response_guidelines: guidelines + setup.fetch('extra_guidelines', []))
    yield
  ensure
    if setup.present?
      Captain::AssistantResponse.where(assistant_id: assistant.id).where.not(id: before).delete_all
      assistant.update!(response_guidelines: guidelines)
      restore_appointments&.call
    end
  end

  private

  # Un caso «sin agenda»: la bandeja no tiene las citas activas mientras dura el intento. Devuelve cómo dejarla como estaba.
  def switch_appointments_off(business)
    captain_inbox = CaptainInbox.find_by(captain_assistant_id: business.assistant.id, inbox_id: business.inbox.id)
    was_on = captain_inbox&.appointments_enabled
    captain_inbox&.update!(appointments_enabled: false)
    -> { captain_inbox&.update!(appointments_enabled: was_on) }
  end

  def build(vertical, number)
    account = create_account(vertical, number)
    assistant = vertical['configured'] == false ? default_assistant(account) : configured_assistant(account, vertical)
    inbox = create_inbox(account, vertical.fetch('vertical'), number)
    CaptainInbox.create!(captain_assistant: assistant, inbox: inbox)
    business = Business.new(vertical: vertical.fetch('vertical'), account: account, assistant: assistant, inbox: inbox)
    business.agenda = Captain::Eval::Agenda.install(business) if vertical['agenda']
    business.messaging = Captain::Eval::Messaging.install(business) if vertical['messaging']
    business.staff = Captain::Eval::Staff.new(business)
    business
  end

  def create_account(vertical, number)
    account = Account.create!(name: "Laboratorio Captain · #{vertical.fetch('business')} #{number}", locale: 'es')
    account.enable_features!('captain_integration', 'captain_integration_v2')
    account
  end

  # Una cuenta nueva ya trae su asistente por defecto (sin conocimiento): es justo el caso «recién creado».
  def default_assistant(account)
    account.captain_assistants.order(:id).first || raise('La cuenta nueva no trae asistente por defecto')
  end

  def configured_assistant(account, vertical)
    attributes = vertical.fetch('assistant')
    assistant = Captain::Assistant.create!(account: account, name: attributes.fetch('name'), description: attributes.fetch('description'),
                                           response_guidelines: attributes.fetch('guidelines'), guardrails: attributes.fetch('guardrails'),
                                           config: { 'reply_delay_seconds' => vertical.fetch('reply_delay_seconds', 6) })
    load_knowledge(assistant, vertical.fetch('knowledge'))
    assistant
  end

  def load_knowledge(assistant, knowledge)
    embedding_service = Captain::Llm::EmbeddingService.new(account_id: assistant.account_id)
    knowledge.each do |pair|
      response = Captain::AssistantResponse.new(assistant: assistant, question: pair.fetch('question'), answer: pair.fetch('answer'),
                                                status: :approved)
      response.validate!
      response.embedding = embedding_service.get_embedding("#{response.question}: #{response.answer}")
      # Un solo insert con su vector: after_commit pediría otro embedding.
      Captain::AssistantResponse.insert_all!([response.attributes.except('id', 'created_at', 'updated_at')]) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def create_inbox(account, vertical, number)
    channel = Channel::Whatsapp.new(
      account: account, phone_number: "+#{FAKE_PHONE_BASE + number}", provider: 'whatsapp_cloud',
      provider_config: { 'api_key' => 'laboratorio-sin-valor', 'phone_number_id' => "8100000000#{number}",
                         'business_account_id' => "9100000000#{number}", 'source' => 'embedded_signup' }
    )
    # Sin llamadas a Meta al crear el canal: ni sincronizar plantillas ni validar credenciales.
    channel.define_singleton_method(:sync_templates) { nil }
    channel.define_singleton_method(:validate_provider_config) { nil }
    channel.save!
    Inbox.create!(account: account, channel: channel, name: "Laboratorio #{vertical}")
  end
end

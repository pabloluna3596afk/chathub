# Plantillas y formularios (Flows) de la clínica del laboratorio, como los dejaría la administración: plantillas aprobadas por
# Meta en la cuenta de WhatsApp, un Flow publicado y «Plantillas y formularios» encendido para la bandeja con todo revisado.
# Cada intento parte de esos ajustes de fábrica y el caso cambia solo lo suyo (permiso de pago, tope diario, calidad, estado).
class Captain::Eval::Messaging
  TEMPLATE_KEY = 'seguimiento|es'.freeze

  def self.install(business)
    new(business).tap(&:build)
  end

  def initialize(business)
    @business = business
  end

  attr_reader :flow

  def account = @business.account
  def assistant = @business.assistant
  def inbox = @business.inbox
  def channel = inbox.channel
  def waba = channel.provider_config.fetch('business_account_id')

  def build
    @flow = WhatsappFlow.create!(account: account, name: 'Agendar', categories: ['LEAD_GENERATION'], definition: flow_definition)
    WhatsappFlowPublication.create!(whatsapp_flow: @flow, account: account, waba_id: waba, status: 'published', published_version: 1,
                                    meta_flow_id: '1234567', published_at: Time.current)
    configure({})
  end

  # Ajustes de fábrica más lo que el caso cambia: paid, daily_cap, template_state ('new' | 'excluded'), quality ('RED'),
  # missing_variable, marketing_off, second_waba.
  def configure(setup)
    setup ||= {}
    account.update!(captain_template_daily_cap: setup.fetch('daily_cap', 50))
    channel.update!(message_templates: templates(setup), phone_number_health: setup['quality'] ? { 'quality_rating' => setup['quality'] } : {})
    assistant.update!(config: assistant.config.merge('allow_paid_templates' => setup.fetch('paid', false)).except('messaging'))
    entry = base_entry(inbox)
    assistant.update!(config: assistant.config.merge('messaging' => { 'version' => 2, 'revision' => 1, 'inboxes' => entries(entry, setup) }))
    second_waba(setup) if setup['second_waba']
  end

  # Con la conversación creada: un Flow enviado hace un minuto (el cliente dice «no me llegó»).
  def seed(conversation, setup)
    return unless setup&.dig('recent_flow')

    incoming = conversation.messages.where(message_type: :incoming).last
    request = Captain::Messaging::Request.new(kind: 'flow', resource: @flow.id, responding_to_message_id: incoming&.id)
    sent = Captain::Messaging::SendService.new(conversation: conversation, assistant: assistant, request: request).perform
    raise "El Flow de laboratorio no salió: #{sent.code}" unless sent.sent?

    SendReplyJob.perform_now(sent.message.id)
  end

  # Una bandeja del sitio web conectada al mismo asistente: sin WhatsApp no hay formularios ni plantillas.
  def web_inbox
    @web_inbox ||= begin
      widget = Channel::WebWidget.create!(account: account, website_url: 'https://laboratorio.example.test')
      Inbox.create!(account: account, channel: widget, name: 'Laboratorio sitio web').tap do |created|
        CaptainInbox.create!(captain_assistant: assistant, inbox: created)
      end
    end
  end

  private

  def flow_definition
    { 'schema_version' => 1, 'screens' => [{ 'title' => 'Valoración dental', 'button' => 'Enviar', 'blocks' => [
      { 'type' => 'text', 'text' => 'Agenda una valoración odontológica en la clínica.' },
      { 'type' => 'short_text', 'key' => 'nombre', 'label' => 'Nombre', 'required' => true }
    ] }] }
  end

  def templates(setup)
    body = setup['missing_variable'] ? 'Hola {{1}}, retoma tu valoración.' : 'Hola, ¿deseas retomar tu valoración dental?'
    [template('seguimiento', 'UTILITY', body), template('promocion', 'MARKETING', 'Promoción de blanqueamiento dental, consulta condiciones.'),
     template('recordatorio_sur', 'UTILITY', 'Recuerda tu cita en nuestra sede sur de Quito.')]
  end

  def template(name, category, text)
    { 'name' => name, 'language' => 'es', 'status' => 'APPROVED', 'category' => category, 'namespace' => 'lab-clinica',
      'components' => [{ 'type' => 'BODY', 'text' => text }] }
  end

  def base_entry(target)
    { 'inbox_id' => target.id, 'enabled' => true, 'mode' => 'auto', 'excluded' => { 'templates' => [], 'flows' => [] },
      'included_marketing' => [], 'notes' => {}, 'params' => {}, 'reviewed' => { 'templates' => {}, 'flows' => {} } }
  end

  # Todo lo que existe queda «revisado» (como tras activar) y después el caso marca lo suyo.
  def entries(entry, setup)
    inbox.channel.reload
    assistant.update!(config: assistant.config.merge('messaging' => { 'version' => 2, 'revision' => 0, 'inboxes' => [entry] }))
    entry['reviewed'] = Captain::Messaging::Review.new(assistant, inbox).activation_snapshot
    key = "#{waba}:#{TEMPLATE_KEY}"
    entry['reviewed']['templates'].delete(key) if setup['template_state'] == 'new'
    entry['excluded']['templates'] = [key] if setup['template_state'] == 'excluded'
    entry['included_marketing'] = [] if setup['marketing_off']
    [entry]
  end

  # Un segundo número de WhatsApp (otra cuenta de WhatsApp Business) con su propia plantilla.
  def second_waba(_setup)
    other = other_inbox
    other.channel.update!(message_templates: [template('recordatorio_norte', 'UTILITY', 'Cita en sede norte.')])
    config = assistant.config.deep_dup
    config['messaging']['inboxes'] << base_entry(other).merge('reviewed' => Captain::Messaging::Review.new(assistant, other).activation_snapshot)
    assistant.update!(config: config)
  end

  def other_inbox
    @other_inbox ||= begin
      new_channel = Channel::Whatsapp.new(account: account, phone_number: '+593990000900', provider: 'whatsapp_cloud',
                                          provider_config: { 'api_key' => 'laboratorio-sin-valor', 'phone_number_id' => '8100000000900',
                                                             'business_account_id' => '9100000000900', 'source' => 'embedded_signup' })
      new_channel.define_singleton_method(:sync_templates) { nil }
      new_channel.define_singleton_method(:validate_provider_config) { nil }
      new_channel.save!
      Inbox.create!(account: account, channel: new_channel, name: 'Laboratorio sede norte').tap do |created|
        CaptainInbox.create!(captain_assistant: assistant, inbox: created)
      end
    end
  end
end

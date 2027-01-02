# Entrada de mensajes por el camino real de WhatsApp: el aviso de Meta (webhook) pasa por el trabajo de entrada
# normal, que crea contacto y conversación y aplica las reglas de activación de Captain. Después se ejecutan los
# trabajos pendientes en el orden en que se programaron, sin saltarse la espera de agrupación: los mensajes de una
# ráfaga se entregan antes de ejecutar nada, así que solo contesta el último, igual que en producción.
class Captain::Eval::Inbound
  MAX_JOBS = 200
  WAIT_WINDOW = 60
  class JobLoop < StandardError; end

  # Paso del reloj simulado entre vueltas del cron de seguimiento (el real corre cada minuto).
  CRON_STEP = 5.minutes

  def initialize(business:, phone:, name: 'Cliente de laboratorio', clock: nil, inbox: nil)
    @clock = clock
    @inbox = inbox || business.inbox
    @business = business
    @phone = phone
    @name = name
    @counter = 0
    @later = []
  end

  # Entrega una ráfaga de textos (los que llegan juntos) y atiende los trabajos que genera. El bloque, si lo hay,
  # corre cuando ya existe la conversación y antes de que Captain responda.
  def deliver(texts)
    with_test_queue do
      Array(texts).each { |text| receive(text) }
      yield conversation if block_given?
      drain
    end
  end

  # Deja pasar un rato con el reloj simulado: cada trabajo programado corre a su hora, no todos de golpe, y el cron de
  # seguimiento da su vuelta como en producción.
  def wait(seconds)
    raise ArgumentError, 'Esperar requiere un reloj simulado' unless @clock

    with_test_queue do
      target = @clock.now + seconds
      interval = [CRON_STEP, seconds / 24].max
      while @clock.now < target
        step = [@clock.now + interval, target].min
        run_until(step)
        @clock.to(step)
        Conversations::CaptainFollowupJob.perform_now
        drain
      end
    end
  end

  # Reenvía el mismo aviso otra vez (Meta repite avisos) para comprobar que no duplica.
  def deliver_twice(text)
    with_test_queue do
      payload = payload_for(text)
      2.times { Webhooks::WhatsappEventsJob.perform_now(payload.deep_dup) }
      drain
    end
  end

  # La conversación donde cayó el mensaje de este cliente (por el id del aviso de WhatsApp; en la web, por su teléfono).
  def conversation
    by_notice = @inbox.conversations.joins(:messages).where('messages.source_id LIKE ?', "wamid.lab.#{@phone}.%").order(:id).last
    by_notice || @inbox.conversations.joins(:contact).where(contacts: { phone_number: "+#{@phone}" }).order(:id).first
  end

  private

  def receive(entry)
    @clock&.tick
    return receive_on_web(entry) if @inbox.web_widget?

    Webhooks::WhatsappEventsJob.perform_now(payload_for(entry))
  end

  # Bandeja del sitio web: el mensaje entra como lo crea el widget (contacto, conversación y mensaje del cliente).
  def receive_on_web(text)
    contact = conversation&.contact || Contact.create!(account: @business.account, name: @name, phone_number: "+#{@phone}")
    chat = conversation || begin
      source = ContactInbox.create!(contact: contact, inbox: @inbox, source_id: SecureRandom.uuid)
      Conversation.create!(account: @business.account, inbox: @inbox, contact: contact, contact_inbox: source, status: :pending)
    end
    chat.messages.create!(account: @business.account, inbox: @inbox, message_type: :incoming, content: text, sender: contact)
  end

  # Un texto, un adjunto { 'media' => 'image' | 'audio', 'text' => pie de foto } o el toque de un botón o de una fila de lista
  # { 'media' => 'button_reply' | 'list_reply', 'id' => valor, 'title' => texto }.
  def message_for(entry, id)
    return { type: 'text', text: { body: entry } } if entry.is_a?(String)

    case entry.fetch('media')
    when 'image' then { type: 'image', image: { id: 'lab-media-image', mime_type: 'image/png', caption: entry['text'] }.compact }
    when 'audio' then { type: 'audio', audio: { id: 'lab-media-audio', mime_type: 'audio/mpeg', voice: true } }
    when 'button_reply', 'list_reply'
      reply = { entry['media'].to_sym => { id: entry.fetch('id'), title: entry.fetch('title') } }
      { type: 'interactive', interactive: reply.merge(type: entry['media']) }
    else raise ArgumentError, "Adjunto desconocido: #{entry['media']}"
    end.merge(from: @phone, id: id, timestamp: Time.current.to_i.to_s)
  end

  def payload_for(entry)
    @counter += 1
    @wamid ||= {}
    id = (@wamid[entry] ||= "wamid.lab.#{@phone}.#{SecureRandom.hex(6)}")
    channel = @business.inbox.channel
    { object: 'whatsapp_business_account',
      entry: [{ id: channel.provider_config['business_account_id'],
                changes: [{ field: 'messages',
                            value: { messaging_product: 'whatsapp',
                                     metadata: { display_phone_number: channel.phone_number.delete('+'),
                                                 phone_number_id: channel.provider_config['phone_number_id'] },
                                     contacts: [{ profile: { name: @name }, wa_id: @phone }],
                                     messages: [message_for(entry, id).reverse_merge(from: @phone, id: id,
                                                                                     timestamp: Time.current.to_i.to_s)] } }] }] }
      .with_indifferent_access
  end

  # Con reloj simulado, los trabajos programados para más tarde se conservan entre turnos y esperas.
  def with_test_queue
    previous = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :test
    ActiveJob::Base.queue_adapter.enqueued_jobs = @later.to_a
    yield
  ensure
    @later = ActiveJob::Base.queue_adapter.enqueued_jobs.dup if @clock
    ActiveJob::Base.queue_adapter = previous
  end

  def drain
    executed = 0
    while (batch = pending_jobs).any?
      batch.each do |job|
        raise JobLoop, "Más de #{MAX_JOBS} trabajos: posible bucle" if (executed += 1) > MAX_JOBS

        perform(job)
      end
    end
  end

  def perform(job)
    @clock&.to(Time.zone.at(job[:at])) if job[:at]
    @clock&.tick
    ActiveJob::Base.execute(job)
  end

  # Ejecuta, a su hora simulada, los trabajos programados hasta el instante dado (los más próximos primero).
  def run_until(time)
    adapter = ActiveJob::Base.queue_adapter
    while (job = adapter.enqueued_jobs.select { |item| item[:at] && item[:at] <= time.to_f }.min_by { |item| item[:at] })
      adapter.enqueued_jobs = adapter.enqueued_jobs.reject { |item| item.equal?(job) }
      perform(job)
      drain
    end
  end

  # Se atienden los trabajos sin espera y los que esperan hasta WAIT_WINDOW (espera de agrupación y reintentos),
  # del más próximo al más lejano. Los programados para más tarde (vigilantes de silencio, cierres) quedan sin ejecutar.
  def pending_jobs
    adapter = ActiveJob::Base.queue_adapter
    limit = Time.current.to_f + WAIT_WINDOW
    due, later = adapter.enqueued_jobs.partition { |job| job[:at].nil? || job[:at] <= limit }
    adapter.enqueued_jobs = later
    due.sort_by { |job| job[:at] || 0 }
  end
end

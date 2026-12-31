# Entrada de mensajes por el camino real de WhatsApp: el aviso de Meta (webhook) pasa por el trabajo de entrada
# normal, que crea contacto y conversación y aplica las reglas de activación de Captain. Después se ejecutan los
# trabajos pendientes en el orden en que se programaron, sin saltarse la espera de agrupación: los mensajes de una
# ráfaga se entregan antes de ejecutar nada, así que solo contesta el último, igual que en producción.
class Captain::Eval::Inbound
  MAX_JOBS = 200
  WAIT_WINDOW = 60
  class JobLoop < StandardError; end

  def initialize(business:, phone:, name: 'Cliente de laboratorio')
    @business = business
    @phone = phone
    @name = name
    @counter = 0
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

  # Reenvía el mismo aviso otra vez (Meta repite avisos) para comprobar que no duplica.
  def deliver_twice(text)
    with_test_queue do
      payload = payload_for(text)
      2.times { Webhooks::WhatsappEventsJob.perform_now(payload.deep_dup) }
      drain
    end
  end

  def conversation
    @business.inbox.conversations.joins(:contact).find_by(contacts: { phone_number: "+#{@phone}" })
  end

  private

  def receive(text)
    Webhooks::WhatsappEventsJob.perform_now(payload_for(text))
  end

  def payload_for(text)
    @counter += 1
    @wamid ||= {}
    id = (@wamid[text] ||= "wamid.lab.#{@phone}.#{SecureRandom.hex(6)}")
    channel = @business.inbox.channel
    { object: 'whatsapp_business_account',
      entry: [{ id: channel.provider_config['business_account_id'],
                changes: [{ field: 'messages',
                            value: { messaging_product: 'whatsapp',
                                     metadata: { display_phone_number: channel.phone_number.delete('+'),
                                                 phone_number_id: channel.provider_config['phone_number_id'] },
                                     contacts: [{ profile: { name: @name }, wa_id: @phone }],
                                     messages: [{ from: @phone, id: id, timestamp: Time.current.to_i.to_s, type: 'text',
                                                  text: { body: text } }] } }] }] }.with_indifferent_access
  end

  def with_test_queue
    previous = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :test
    ActiveJob::Base.queue_adapter.enqueued_jobs = []
    yield
  ensure
    ActiveJob::Base.queue_adapter = previous
  end

  def drain
    executed = 0
    while (batch = pending_jobs).any?
      batch.each do |job|
        raise JobLoop, "Más de #{MAX_JOBS} trabajos: posible bucle" if (executed += 1) > MAX_JOBS

        ActiveJob::Base.execute(job)
      end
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

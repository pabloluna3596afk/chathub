module CaptainEval; end

module CaptainEval::ReferenceResolutionHook
  def getaddresses(name)
    return ['93.184.216.34'] if name == 'reference.lab.example' && CaptainEval::Externals.current

    super
  end
end

Resolv.singleton_class.prepend(CaptainEval::ReferenceResolutionHook)

# La transcripción de audio queda fuera de la batería, igual en modo simulado y real: un texto fijo por caso.
# Solo actúa mientras hay una corrida en curso; sin ella, el servicio funciona como siempre.
module CaptainEval::TranscriptionHook
  def perform
    externals = CaptainEval::Externals.current
    return super unless externals

    text = externals.transcription
    text.present? ? { success: true, transcriptions: text } : { error: 'laboratorio: sin transcripcion' }
  end
end

# En el laboratorio la dirección de un adjunto apunta a http://localhost:3000, donde nadie contesta: el modelo no recibiría la foto.
# Durante una corrida, el archivo se entrega desde su ruta local (RubyLLM la acepta y la manda como contenido). El producto no cambia.
module CaptainEval::AttachmentAddressHook
  def download_url
    url = super
    CaptainEval::Externals.current&.remember_file(url, self) if url.present?
    url
  end
end

module CaptainEval::ModelAttachmentHook
  def initialize(source, **)
    path = CaptainEval::Externals.current&.local_file(source)
    super(path || source, **)
  end
end

# Servicios externos simulados con WebMock para la batería de Captain. Con la red bloqueada, cualquier llamada que no
# esté aquí falla en voz alta. Meta cuenta las llamadas; Google, Shopify y el correo contestan vacío y correcto.
class CaptainEval::Externals
  include WebMock::API

  attr_reader :meta_requests, :google_requests, :provider_failures
  attr_accessor :calendar_error, :busy, :transcription, :media, :failure_allowance

  # simulation: la IA de referencia (modo simulado) o nil (modo real: solo se abre api.openai.com).
  def initialize(simulation: nil)
    @simulation = simulation
    @meta_requests = []
    @provider_failures = 0
    reset_calendar
  end

  class << self
    attr_accessor :current

    # Una sola vez: cuenta las respuestas con error del proveedor de IA (también las que se reintentan).
    def count_provider_failures
      return if @counting

      @counting = true
      WebMock.after_request { |request, response| current&.note_provider_response(request, response) }
      WebMock.globally_stub_request { |request| current&.halt_response(request) }
    end
  end

  def note_provider_response(request, response)
    return unless request.uri.host == 'api.openai.com' && response.status.first.to_i >= 400
    return if response.headers.to_h['X-Captain-Eval-Halt']

    @provider_failures += 1
  end

  # Con el tope casi agotado, las llamadas al proveedor se cortan aquí (sin salir a la red) en vez de seguir reintentando.
  def halt_response(request)
    return unless request.uri.host == 'api.openai.com' && @failure_allowance && @provider_failures >= @failure_allowance

    { status: 429, headers: { 'X-Captain-Eval-Halt' => '1' }, body: '{"error":{"message":"tope de gasto de la evaluacion"}}' }
  end

  def install
    self.class.current = self
    self.class.count_provider_failures
    stub_meta
    stub_calendar
    stub_media
    stub_other_services
    install_transcription
    install_attachment_files
    stub_embeddings if @simulation
    self
  end

  def begin_attempt(item)
    @meta_requests = []
    @provider_failures = 0
    reset_calendar
    @busy = Array(item.dig('setup', 'calendar', 'busy')).dup
    @media = item.dig('setup', 'image_fixture')
    @transcription = nil
    @reference_text = item.dig('setup', 'http_reference')
    @simulation&.begin_attempt(item)
  end

  def meta_calls = @meta_requests.size

  def remember_file(url, attachment)
    return unless attachment.file.attached? && attachment.file.blob.service.respond_to?(:path_for)

    (@local_files ||= {})[url] = attachment.file.blob.service.path_for(attachment.file.blob.key)
  end

  def local_file(source) = source.is_a?(String) ? (@local_files || {})[source] : nil

  # Qué se mandó por WhatsApp (text, template, interactive:flow...), para que los casos cuenten envíos reales.
  def meta_kinds = @meta_requests.pluck(:kind).compact

  def google_calls = @google_requests

  private

  def stub_meta
    stub_request(:any, %r{\Ahttps://graph\.facebook\.com/}).to_return do |request|
      @meta_requests << { method: request.method.to_s, path: request.uri.path, kind: message_kind(request) }
      { status: 200, headers: { 'Content-Type' => 'application/json' },
        body: { messaging_product: 'whatsapp', contacts: [{ input: '0', wa_id: '0' }],
                messages: [{ id: "wamid.lab.#{@meta_requests.size}" }] }.to_json }
    end
  end

  def message_kind(request)
    body = JSON.parse(request.body.to_s)
    body['type'] == 'interactive' ? "interactive:#{body.dig('interactive', 'type')}" : body['type']
  rescue JSON::ParserError
    nil
  end

  def reset_calendar
    @google_requests = []
    @calendar_error = false
    @busy = []
    @created = 0
  end

  # Google Calendar simulado: lee las citas de la base, anota cada llamada y puede caerse o devolver horas ocupadas.
  def stub_calendar
    stub_request(:any, %r{\Ahttps://www\.googleapis\.com/calendar/v3/}).to_return do |request|
      @google_requests << { 'method' => request.method.to_s.upcase, 'path' => request.uri.path }
      next { status: 503, body: '{"error":{"message":"laboratorio: calendario caido"}}' } if @calendar_error

      { status: 200, headers: { 'Content-Type' => 'application/json' }, body: calendar_body(request).to_json }
    end
  end

  def calendar_body(request)
    path = request.uri.path
    return {} if request.method == :delete
    return free_busy(request) if path.end_with?('/freeBusy')
    return { items: busy_items } if request.method == :get && path.end_with?('/events')

    return stored_event(path.split('/').last) if request.method == :get

    created = request.method == :post
    JSON.parse(request.body.to_s).merge('id' => created ? "lab-creado-#{@created += 1}" : path.split('/').last, 'etag' => 'lab')
  end

  def stored_event(google_event_id)
    event = CalendarEvent.find_by!(google_event_id: google_event_id)
    { id: event.google_event_id, etag: 'lab', summary: event.summary, start: { dateTime: event.start_at.iso8601 },
      end: { dateTime: event.end_at.iso8601 } }
  end

  def free_busy(request)
    ids = JSON.parse(request.body.to_s).fetch('items', []).pluck('id')
    spans = @busy.map { |range| { start: range.fetch('from'), end: range.fetch('to') } }
    { calendars: ids.index_with { { busy: spans } } }
  end

  def busy_items
    @busy.each_with_index.map do |range, index|
      { id: "ocupado-#{index}", summary: 'Ocupado', start: { dateTime: range.fetch('from') }, end: { dateTime: range.fetch('to') } }
    end
  end

  # Descarga de adjuntos de WhatsApp: Meta responde con la dirección y la dirección entrega el archivo del caso.
  def stub_media
    stub_request(:get, %r{\Ahttps://graph\.facebook\.com/v\d+\.\d+/lab-media-}).to_return do |request|
      { status: 200, headers: { 'Content-Type' => 'application/json' },
        body: { url: "https://lookaside.lab.example/#{request.uri.path.split('/').last}", mime_type: 'x' }.to_json }
    end
    stub_request(:get, %r{\Ahttps://lookaside\.lab\.example/lab-media-}).to_return do |request|
      kind = request.uri.path.include?('lab-media-image') ? 'image' : 'audio'
      body = kind == 'image' && @media ? File.binread(Rails.root.join('spec/fixtures/captain_eval', @media)) : MEDIA_FILES.fetch(kind).call
      { status: 200, headers: { 'Content-Type' => kind == 'image' ? 'image/png' : 'audio/mpeg' }, body: body }
    end
  end

  MEDIA_FILES = { 'image' => -> { File.binread(Rails.root.join('spec/fixtures/captain_eval/diente-demo.png')) },
                  'audio' => -> { File.binread(Rails.root.join('spec/assets/sample.mp3')) } }.freeze

  def install_transcription
    return if Messages::AudioTranscriptionService <= CaptainEval::TranscriptionHook

    Messages::AudioTranscriptionService.prepend(CaptainEval::TranscriptionHook)
  end

  def install_attachment_files
    Attachment.prepend(CaptainEval::AttachmentAddressHook) unless Attachment <= CaptainEval::AttachmentAddressHook
    return if RubyLLM::Attachment <= CaptainEval::ModelAttachmentHook

    RubyLLM::Attachment.prepend(CaptainEval::ModelAttachmentHook)
  end

  def stub_other_services
    stub_request(:get, 'https://reference.lab.example/reference').to_return do
      { status: 200, headers: { 'Content-Type' => 'text/plain' }, body: @reference_text.to_s }
    end
    json = { status: 200, headers: { 'Content-Type' => 'application/json' }, body: '{}' }
    stub_request(:any, %r{\Ahttps://[a-z0-9-]+\.myshopify\.com/}).to_return(json)
    stub_request(:post, %r{\Ahttps://api\.(sendgrid\.com|mailgun\.net)/}).to_return(status: 200, body: '{}')
    # A contact saved with an email makes Chatwoot look for its avatar: there is none in the lab.
    stub_request(:get, %r{\Ahttps://www\.gravatar\.com/}).to_return(status: 404)
  end

  def stub_embeddings
    vector = Array.new(1536, 0.0).tap { |values| values[0] = 1.0 }
    stub_request(:post, %r{/embeddings\z}).to_return(
      status: 200, headers: { 'Content-Type' => 'application/json' },
      body: { data: [{ embedding: vector }], usage: { prompt_tokens: 1, total_tokens: 1 } }.to_json
    )
  end
end

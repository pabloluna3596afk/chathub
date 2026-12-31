module CaptainEval; end

# Servicios externos simulados con WebMock para la batería de Captain. Con la red bloqueada, cualquier llamada que no
# esté aquí falla en voz alta. Meta cuenta las llamadas; Google, Shopify y el correo contestan vacío y correcto.
class CaptainEval::Externals
  include WebMock::API

  attr_reader :meta_requests

  # simulation: la IA de referencia (modo simulado) o nil (modo real: solo se abre api.openai.com).
  def initialize(simulation: nil)
    @simulation = simulation
    @meta_requests = []
  end

  def install
    stub_meta
    stub_other_services
    stub_embeddings if @simulation
    self
  end

  def begin_attempt(item)
    @meta_requests = []
    @simulation&.begin_attempt(item)
  end

  def meta_calls = @meta_requests.size

  private

  def stub_meta
    stub_request(:any, %r{\Ahttps://graph\.facebook\.com/}).to_return do |request|
      @meta_requests << { method: request.method.to_s, path: request.uri.path }
      { status: 200, headers: { 'Content-Type' => 'application/json' },
        body: { messaging_product: 'whatsapp', contacts: [{ input: '0', wa_id: '0' }],
                messages: [{ id: "wamid.lab.#{@meta_requests.size}" }] }.to_json }
    end
  end

  def stub_other_services
    json = { status: 200, headers: { 'Content-Type' => 'application/json' }, body: '{}' }
    stub_request(:any, %r{\Ahttps://www\.googleapis\.com/}).to_return(json)
    stub_request(:any, %r{\Ahttps://[a-z0-9-]+\.myshopify\.com/}).to_return(json)
    stub_request(:post, %r{\Ahttps://api\.(sendgrid\.com|mailgun\.net)/}).to_return(status: 200, body: '{}')
  end

  def stub_embeddings
    vector = Array.new(1536, 0.0).tap { |values| values[0] = 1.0 }
    stub_request(:post, %r{/embeddings\z}).to_return(
      status: 200, headers: { 'Content-Type' => 'application/json' },
      body: { data: [{ embedding: vector }], usage: { prompt_tokens: 1, total_tokens: 1 } }.to_json
    )
  end
end

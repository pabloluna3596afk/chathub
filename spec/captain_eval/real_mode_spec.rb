require 'rails_helper'
require_relative 'support'

# El modo real se prueba sin salir a la red: solo se comprueba qué dejaría pasar y cómo cuenta los errores del proveedor.
RSpec.describe 'Modo real (con dobles, sin red)' do # rubocop:disable RSpec/DescribeClass
  after do
    WebMock.disable_net_connect!(allow_localhost: true)
    CaptainEval::Simulation.active = nil
  end

  it 'only lets api.openai.com out and keeps everything else blocked' do
    CaptainEval::Support.real_runner(env: {})
    expect(WebMock.net_connect_allowed?(URI('https://api.openai.com/v1/chat/completions'))).to be true
    blocked = %w[https://graph.facebook.com/v20.0/1/messages https://www.googleapis.com/calendar/v3/calendars https://example.com/
                 https://lookaside.fbsbx.com/file https://api.shopify.com/x http://169.254.169.254/latest/meta-data]
    blocked.each { |url| expect(WebMock.net_connect_allowed?(URI(url))).to be(false), url }
    expect { Net::HTTP.get(URI('https://example.com/')) }.to raise_error(WebMock::NetConnectNotAllowedError)
  end

  it 'counts every request the provider rejects (retries included) against the spending cap' do
    key = 'clave-falsa-sin-valor'
    env = { 'CAPTAIN_EVAL_REAL' => '1', 'CAPTAIN_EVAL_API_KEY' => key, 'CAPTAIN_EVAL_MAX_USD' => '0.05', 'REPEAT' => '3', 'IDS' => 'citas-07',
            'CAPTAIN_EVAL_DIR' => Dir.mktmpdir('captain-eval') }
    runner = CaptainEval::Support.real_runner(env: env)
    vector = Array.new(1536, 0.0).tap { |values| values[0] = 1.0 }
    # El proveedor rechaza todo salvo los embeddings (el laboratorio los necesita para cargar el conocimiento).
    WebMock.stub_request(:post, %r{\Ahttps://api\.openai\.com/}).to_return(status: 500, body: '{"error":{"message":"boom"}}')
    WebMock.stub_request(:post, %r{\Ahttps://api\.openai\.com/v1/embeddings}).to_return(
      status: 200, headers: { 'Content-Type' => 'application/json' }, body: { data: [{ embedding: vector }],
                                                                              usage: { prompt_tokens: 1, total_tokens: 1 } }.to_json
    )
    result = runner.perform
    data = JSON.parse(File.read(result[:json]))
    expect(data['usage']['failed_requests']).to be >= 1
    expect(data['usage']['cost_usd'].to_d).to be > 0
    # El tope se respeta: los errores gastaron cupo y la corrida se detuvo antes de pasarse.
    expect(data['usage']['cost_usd'].to_d).to be <= '0.05'.to_d
    expect(data['usage']['attempts']).to be < 3
  end
end

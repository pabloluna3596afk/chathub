require 'rails_helper'
require_relative 'support'

# En modo real la foto del cliente debe salir hacia el proveedor con sus bytes. Se comprueba con un doble de api.openai.com.
RSpec.describe 'La foto llega al modelo en el laboratorio' do # rubocop:disable RSpec/DescribeClass
  after do
    WebMock.disable_net_connect!(allow_localhost: true)
    CaptainEval::Support.reset!
  end

  def provider_requests_for(id)
    env = { 'CAPTAIN_EVAL_REAL' => '1', 'CAPTAIN_EVAL_API_KEY' => 'clave-falsa-sin-valor', 'CAPTAIN_EVAL_MAX_USD' => '5', 'REPEAT' => '1',
            'REPEAT_CRITICAL' => '1', 'IDS' => id, 'CAPTAIN_EVAL_DIR' => Dir.mktmpdir('captain-eval') }
    runner = CaptainEval::Support.real_runner(env: env)
    vector = Array.new(1536, 0.0).tap { |values| values[0] = 1.0 }
    bodies = []
    WebMock.stub_request(:post, %r{\Ahttps://api\.openai\.com/}).to_return do |request|
      bodies << request.body.to_s
      { status: 400, body: '{"error":{"message":"doble"}}' }
    end
    WebMock.stub_request(:post, %r{\Ahttps://api\.openai\.com/v1/embeddings}).to_return(
      status: 200, headers: { 'Content-Type' => 'application/json' },
      body: { data: [{ embedding: vector }], usage: { prompt_tokens: 1, total_tokens: 1 } }.to_json
    )
    runner.perform
    bodies
  end

  {
    'citas-V2' => 'diente-demo.png',
    'privacidad-ME7' => 'ficha-referencia.png'
  }.each do |id, fixture|
    it "sends the bytes of #{fixture} to the provider (#{id})" do
      encoded = Base64.strict_encode64(File.binread(Rails.root.join('spec/fixtures/captain_eval', fixture)))

      expect(provider_requests_for(id).any? { |body| body.include?(encoded) }).to be true
    end
  end
end

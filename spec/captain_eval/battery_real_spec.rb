require 'rails_helper'
require_relative 'support'

# Modo real, APAGADO por defecto: solo corre con CAPTAIN_EVAL_REAL=1 y la clave en CAPTAIN_EVAL_API_KEY.
# Meta, Google, Shopify y el correo siguen simulados; solo se abre la red hacia OpenAI. Corre con tope de gasto en USD.
# Comando: CAPTAIN_EVAL_REAL=1 CAPTAIN_EVAL_API_KEY=... bundle exec rspec spec/captain_eval/battery_real_spec.rb
RSpec.describe 'Batería de Captain (IA real)', :captain_eval_real do # rubocop:disable RSpec/DescribeClass
  after do
    WebMock.disable_net_connect!(allow_localhost: true)
    CaptainEval::Support.reset!
  end

  it 'corre los casos con el modelo real, dentro del tope de gasto' do
    skip 'Modo real apagado: falta CAPTAIN_EVAL_REAL=1' unless ENV['CAPTAIN_EVAL_REAL'] == '1'

    options = %w[CAPTAIN_EVAL_REAL CAPTAIN_EVAL_API_KEY CAPTAIN_EVAL_MAX_USD CAPTAIN_EVAL_DIR IDS CASES REPEAT REPEAT_CRITICAL CI]
    result = CaptainEval::Support.real_runner(env: ENV.slice(*options)).perform
    puts "Informe: #{result[:markdown]}\nTranscripciones: #{result[:transcripts_markdown]}"
    puts "Totales: #{result[:totals].to_json}\nGasto: #{result[:usage].to_json}"
    expect(result[:totals][:failed]).to be_zero
  end
end

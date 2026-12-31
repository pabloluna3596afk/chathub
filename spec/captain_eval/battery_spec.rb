require 'rails_helper'
require_relative 'support'

# Batería de Captain con IA simulada: los mensajes entran por el webhook de WhatsApp, pasan por el trabajo de entrada
# normal y Captain responde con su código real; solo el modelo es un guion. Meta, Google, Shopify y el correo van con WebMock.
RSpec.describe 'Batería de Captain (IA simulada)' do # rubocop:disable RSpec/DescribeClass
  after { CaptainEval::Simulation.active = nil }

  def failure_reasons(item)
    item['attempts'].flat_map do |attempt|
      failed = Array(attempt['checks']).reject { |check| check['passed'] }.pluck('reason')
      failed + [attempt['error'],
                ("herramientas=#{attempt['tools']} respuesta=#{attempt['response'].to_s[0, 160]} hechos=#{attempt['effects']}" if failed.any?)]
    end.compact
  end

  it 'pasa todos los casos ejecutables y deja los pendientes a la vista' do
    result = CaptainEval::Support.simulated_runner(env: ENV.slice('IDS', 'CASES', 'REPEAT')).perform
    data = JSON.parse(File.read(result[:json]))
    failed = data['cases'].select { |item| item['status'] == 'fail' }
    detail = failed.map { |item| "#{item['id']}: #{failure_reasons(item).join('; ')}" }
    raise "Casos que fallan:\n#{detail.join("\n")}" if detail.any? # el texto completo, sin recortar

    expect(data['totals']).to include('failed' => 0)
    expect(data['totals']['executed']).to be > 30
  end
end

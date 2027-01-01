require 'rails_helper'
require 'tmpdir'

RSpec.describe Captain::Eval::Report do
  let(:budget) { Captain::Eval::Budget.new(limit_usd: 5) }
  let(:attempt) do
    { passed: false, response: "Respuesta completa | con salto\ny más texto", replies: [['Respuesta completa | con salto']], tools: ['faq_lookup'],
      handoff: false, notes: [], meta_calls: 1, usage: { cost_usd: '0.0001' }, error: 'error simulado',
      checks: [{ check: 'includes_any', passed: false, reason: 'includes_any: esperado ["40"]' }] }
  end
  let(:results) do
    [{ id: 'citas-01', vertical: 'citas', area: 'precio', critical: true, origin: 'develop', type: '01', turns: ['hola'], status: 'fail',
       passed: false, attempts: [attempt] },
     { id: 'citas-A1', vertical: 'citas', area: 'citas', critical: false, origin: 'feat/captain-eval A1', type: 'A1', turns: ['cita'],
       status: 'pending', passed: nil, reason: 'Necesita la agenda', attempts: [] },
     { id: 'tienda-01', vertical: 'tienda', area: 'conocimiento', critical: false, origin: 'develop', type: '01', turns: ['hola'], status: 'pass',
       passed: true, attempts: [attempt.merge(passed: true, error: nil, checks: [])] }]
  end

  def write(directory)
    budget.record(model: 'gpt-6-luna', input_tokens: 2_000, cached_input_tokens: 1_000, output_tokens: 100)
    described_class.new(results: results, started_at: 1.minute.ago, budget: budget, settings: { mode: :simulated }, directory: directory).write
  end

  it 'separates executed, passed and pending cases and reports the cost' do
    Dir.mktmpdir do |directory|
      data = JSON.parse(File.read(write(directory)[:json]))
      expect(data['totals']).to include('total' => 3, 'executed' => 2, 'passed' => 1, 'failed' => 1, 'pending' => 1, 'pass_percent' => 50.0)
      expect(data['by_area']['precio']).to include('executed' => 1, 'passed' => 0)
      expect(data['usage']).to include('limit_usd' => '5.0', 'stopped_by_budget' => false)
      expect(data['usage']['tokens']).to include('input_tokens' => 2_000, 'output_tokens' => 100)
    end
  end

  it 'escapes table cells and shows pending reasons and failed checks' do
    Dir.mktmpdir do |directory|
      markdown = File.read(write(directory)[:markdown])
      expect(markdown).to include('error simulado', 'includes_any: esperado', 'PENDING | Necesita la agenda')
    end
  end

  it 'writes transcripts in JSON and Markdown for an independent reader, only for cases that ran' do
    Dir.mktmpdir do |directory|
      files = write(directory)
      transcripts = JSON.parse(File.read(files[:transcripts]))
      expect(transcripts.pluck('id')).to eq(%w[citas-01 tienda-01])
      expect(transcripts.first['attempts'].first).to include('tools' => ['faq_lookup'], 'meta_calls' => 1)
      reading = File.read(files[:transcripts_markdown])
      expect(reading).to include('**Cliente:** hola', '**Captain:** Respuesta completa | con salto', 'crítico')
    end
  end
end

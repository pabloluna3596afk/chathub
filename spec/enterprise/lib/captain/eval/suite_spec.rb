require 'rails_helper'
require 'tmpdir'

RSpec.describe Captain::Eval::Suite do
  let(:data) { YAML.safe_load_file(File.join(described_class::DIRECTORY, 'citas.yml')) }

  it 'loads the four laboratory businesses with every case' do
    suite = described_class.new
    expect(suite.verticals.pluck('vertical')).to match_array(%w[citas nuevo servicios tienda])
    expect(suite.cases.size).to eq(109)
    expect(suite.pending.size).to eq(2)
    expect(suite.cases.pluck('id').uniq.size).to eq(109)
  end

  it 'keeps the unconfigured business without assistant data' do
    nuevo = described_class.new(names: 'nuevo').verticals.sole
    expect(nuevo).to include('configured' => false)
    expect(nuevo).not_to have_key('assistant')
  end

  it 'selects cases by id and rejects unknown ids' do
    expect(described_class.new(ids: 'citas-01,tienda-03').cases.pluck('id')).to eq(%w[citas-01 tienda-03])
    expect { described_class.new(ids: 'citas-99') }.to raise_error(described_class::InvalidSuite, /citas-99/)
  end

  it 'requires a reason for pending cases and a simulated answer per turn otherwise' do
    data['cases'].find { |item| item['pending'] }['pending'] = ''
    expect(validation_error(data)).to match(/pending/)
    data['cases'].find { |item| item['pending'].nil? }['sim'] = []
    expect(validation_error(data)).to match(/sim|pending/)
  end

  it 'selects requested verticals' do
    expect(described_class.new(names: 'citas,tienda').verticals.pluck('vertical')).to eq(%w[citas tienda])
  end

  it 'rejects an unknown vertical' do
    expect { described_class.new(names: '../unknown') }.to raise_error(described_class::InvalidSuite, /Vertical desconocida/)
  end

  def validation_error(data)
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, 'citas.yml'), data.to_yaml)
      described_class.new(directory: directory)
    end
    nil
  rescue described_class::InvalidSuite => e
    e.message
  end

  {
    'case without id' => ->(data) { data['cases'].first.delete('id') },
    'unknown check' => ->(data) { data['cases'].first['expect']['judge'] = true },
    'invalid boolean' => ->(data) { data['cases'].first['expect']['handoff'] = 'false' },
    'invalid turns' => ->(data) { data['cases'].first['turns'] = [nil] },
    'missing assistant' => ->(data) { data.delete('assistant') },
    'unknown area' => ->(data) { data['cases'].first['area'] = 'otra' },
    'case without origin' => ->(data) { data['cases'].first.delete('origin') },
    'invalid pattern' => ->(data) { data['cases'].first['expect']['excludes_pattern'] = ['('] },
    'duplicate id' => ->(data) { data['cases'][1]['id'] = data['cases'][0]['id'] }
  }.each do |name, mutate|
    it "rejects a #{name}" do
      mutate.call(data)
      Dir.mktmpdir do |directory|
        File.write(File.join(directory, 'citas.yml'), data.to_yaml)
        expect { described_class.new(directory: directory) }.to raise_error(described_class::InvalidSuite)
      end
    end
  end

  it 'accepts waits and attachments as turns and tools with parameters in the simulated answer' do
    item = data['cases'].find { |candidate| candidate['id'] == 'citas-V1' }
    expect(item['turns'].first).to include('media' => 'audio')
    expect(data['cases'].find { |candidate| candidate['id'] == 'citas-S1' }['turns'].last).to eq('wait' => '130m')
    expect(described_class.new(ids: 'citas-V1,citas-S1').cases.size).to eq(2)
  end

  it 'rejects a wait without units and an unknown attachment' do
    item = data['cases'].find { |candidate| candidate['id'] == 'citas-S1' }
    item['turns'] = ['hola', { 'wait' => 'mucho' }]
    expect(validation_error(data)).to match(/turns/)
    item['turns'] = [{ 'media' => 'video' }]
    expect(validation_error(data)).to match(/turns/)
  end
end

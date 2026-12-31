require 'rails_helper'
require_relative '../../../../captain_eval/support'

RSpec.describe Captain::Eval::Runner do
  after { CaptainEval::Support.reset! }

  def perform(env: {}, **)
    result = CaptainEval::Support.simulated_runner(env: env, **).perform
    [result, JSON.parse(File.read(result[:json]))]
  end

  def real_env(extra = {})
    { 'CAPTAIN_EVAL_REAL' => '1', 'CAPTAIN_EVAL_API_KEY' => 'clave-falsa-de-prueba' }.merge(extra)
  end

  it 'leaves the audio transcription service untouched once the run is over' do
    CaptainEval::Support.simulated_runner
    account = create(:account, audio_transcriptions: false)
    message = create(:message, account: account, conversation: create(:conversation, account: account))
    service = Messages::AudioTranscriptionService.new(message.attachments.create!(account: account, file_type: :audio))

    expect(service.perform[:error]).to start_with('laboratorio')
    CaptainEval::Support.reset!
    expect(service.perform[:error]).not_to start_with('laboratorio')
  end

  describe 'guards' do
    it 'refuses in CI' do
      expect { CaptainEval::Support.simulated_runner(env: { 'CI' => 'true' }).perform }.to raise_error(described_class::Refused, /CI/)
    end

    it 'refuses without the external simulations' do
      expect { described_class.new(env: {}).perform }.to raise_error(described_class::Refused, /Meta/)
    end

    it 'keeps the real mode off unless CAPTAIN_EVAL_REAL=1 and a key is in CAPTAIN_EVAL_API_KEY' do
      expect(CaptainEval::Support.simulated_runner.mode).to eq(:simulated)
      expect { CaptainEval::Support.simulated_runner(env: { 'CAPTAIN_EVAL_REAL' => '1' }, mode: :real).perform }
        .to raise_error(described_class::Refused, /CAPTAIN_EVAL_API_KEY/)
      expect { CaptainEval::Support.simulated_runner(env: { 'CAPTAIN_EVAL_API_KEY' => 'x' }, mode: :real).perform }
        .to raise_error(described_class::Refused, /CAPTAIN_EVAL_REAL=1/)
      expect(described_class.new(env: { 'CAPTAIN_EVAL_REAL' => '1' }).mode).to eq(:real)
    end

    it 'never prints or stores the key in reports' do
      result, = perform(env: real_env('IDS' => 'citas-07'), mode: :real)
      expect(File.read(result[:json]) + File.read(result[:markdown]) + File.read(result[:transcripts])).not_to include('clave-falsa-de-prueba')
    end

    it 'makes no real call: the only OpenAI requests are the simulated embeddings, never a chat completion' do
      perform(env: { 'IDS' => 'citas-01' })
      expect(WebMock).not_to have_requested(:any, %r{openai\.com/v1/(chat|responses)})
      expect(WebMock).to have_requested(:post, %r{openai\.com/v1/embeddings}).at_least_once
      hosts = WebMock::RequestRegistry.instance.requested_signatures.hash.keys.map { |signature| signature.uri.host }.uniq
      expect(hosts).to match_array(%w[api.openai.com graph.facebook.com])
    end
  end

  describe 'selection and repetitions' do
    it 'runs only the requested ids, and never the pending ones' do
      _result, data = perform(env: { 'IDS' => 'citas-07,tienda-07' })
      expect(data['cases'].pluck('id')).to eq(%w[citas-07 tienda-07])
      expect(data['totals']).to include('executed' => 2, 'failed' => 0)
    end

    it 'reports pending cases without running them' do
      _result, data = perform(env: { 'IDS' => 'citas-S5,citas-07' })
      expect(data['cases'].find { |item| item['id'] == 'citas-S5' }).to include('status' => 'pending', 'attempts' => [])
      expect(data['totals']).to include('pending' => 1, 'executed' => 1)
    end

    it 'uses 3 repetitions, and 5 for critical cases, in real mode' do
      _result, data = perform(env: real_env('IDS' => 'citas-07,citas-02'), mode: :real)
      attempts = data['cases'].to_h { |item| [item['id'], item['attempts'].size] }
      expect(attempts).to eq('citas-07' => 3, 'citas-02' => 5)
    end

    it 'takes the repetitions from REPEAT and REPEAT_CRITICAL' do
      _result, data = perform(env: { 'IDS' => 'citas-07,citas-02', 'REPEAT' => '2', 'REPEAT_CRITICAL' => '4' })
      expect(data['cases'].to_h { |item| [item['id'], item['attempts'].size] }).to eq('citas-07' => 2, 'citas-02' => 4)
    end
  end

  describe 'spending' do
    it 'counts input, cached input and output tokens and the cost of every attempt' do
      _result, data = perform(env: { 'IDS' => 'citas-07', 'REPEAT' => '2' })
      expect(data['usage']['tokens']).to include('input_tokens' => 3_600, 'cached_input_tokens' => 2_400, 'output_tokens' => 120)
      attempt = data['cases'].sole['attempts'].first
      expect(attempt['usage']).to include('input_tokens' => 1_800, 'cached_input_tokens' => 1_200, 'output_tokens' => 60)
      expect(BigDecimal(attempt['usage']['cost_usd'])).to eq(((600 * 0.10) + (1_200 * 0.01) + (60 * 0.50)).to_d / 1_000_000)
    end

    it 'cuts before exceeding the limit and leaves the rest as not run' do
      env = real_env('IDS' => 'citas-07,tienda-07,servicios-07', 'CAPTAIN_EVAL_MAX_USD' => '0.06', 'REPEAT' => '1')
      _result, data = perform(env: env, mode: :real, tokens: { input: 0, cached: 0, output: 100_000 })
      expect(data['cases'].pluck('status')).to eq(%w[pass not_run not_run])
      expect(BigDecimal(data['usage']['cost_usd'])).to be <= BigDecimal('0.06')
      expect(data['usage']).to include('stopped_by_budget' => true)
      expect(data['totals']).to include('not_run' => 2)
    end

    it 'does not start anything when the first attempt cannot fit in the limit' do
      _result, data = perform(env: real_env('IDS' => 'citas-07', 'CAPTAIN_EVAL_MAX_USD' => '0.001'), mode: :real)
      expect(data['cases'].sole).to include('status' => 'not_run')
      expect(BigDecimal(data['usage']['cost_usd'])).to eq(0)
    end

    it 'defaults to the approved limit of 5 USD in real mode' do
      expect(described_class.new(env: real_env, externals: Object.new, mode: :real).settings[:max_usd]).to eq('5.0')
    end
  end

  describe 'reports' do
    it 'writes the transcripts so a separate reader can judge them, with the paid judge off' do
      result, data = perform(env: { 'IDS' => 'citas-01' })
      expect(data['settings']['judge']).to include('apagado')
      reading = File.read(result[:transcripts_markdown])
      expect(reading).to include('citas-01', '**Cliente:** ¿Atienden los sábados?', 'Los sábados atendemos de 9:00 a 13:00.')
      expect(JSON.parse(File.read(result[:transcripts])).first['attempts'].first).to include('tools' => ['faq_lookup'], 'handoff' => false)
    end
  end
end

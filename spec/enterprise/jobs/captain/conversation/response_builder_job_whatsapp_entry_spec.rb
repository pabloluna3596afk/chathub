require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# the customer writes through the WhatsApp webhook; the queued job runs; Meta receives the reply.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'from the WhatsApp webhook' do
  before do
    captain_whatsapp_setup
    use_fake_model { |_history, call| "Respuesta #{call}" }
  end

  it 'answers a first message once and the answer reaches Meta' do
    customer_writes('Hola, ¿qué horario tienen?')
    run_queued_jobs

    expect(public_replies.pluck(:content)).to eq(['Respuesta 1'])
    expect(meta_sends.pluck(:text)).to eq(['Respuesta 1'])
    expect(gx_conversation.ai_assignee).to eq(gx_assistant)
  end

  it 'the same Meta notice delivered twice does not produce a second answer' do
    2.times { customer_writes('Hola', id: 'wamid.same-notice') }
    run_queued_jobs

    expect(gx_conversation.messages.incoming.count).to eq(1)
    expect(public_replies.count).to eq(1)
    expect(gx_model.calls.size).to eq(1)
  end

  it 'four messages in a row get one answer that sees all of them' do
    ['Hola', 'quiero una cita', 'para mañana', 'por la tarde'].each { |text| customer_writes(text) }
    run_queued_jobs

    expect(public_replies.count).to eq(1)
    expect(gx_model.calls.size).to eq(1)
    seen = gx_model.calls.first.pluck(:content).join(' ')
    expect(seen).to include('Hola').and include('por la tarde')
  end

  it 'waits the configured delay before answering' do
    customer_writes('Hola')
    job = enqueued_jobs.find { |item| item['job_class'] == described_class.name }

    expect(job['scheduled_at']).to be_present
    expect(Time.zone.parse(job['scheduled_at']) - Time.current).to be_within(2).of(6)
  end

  it 'a message that arrives while the model is thinking discards the old answer and answers the new one' do
    customer_writes('Hola')
    use_fake_model do |_history, call|
      customer_writes('Mejor dime el precio') if call == 1
      "Respuesta #{call}"
    end
    run_queued_jobs

    expect(public_replies.pluck(:content)).to eq(['Respuesta 2'])
    expect(meta_sends.pluck(:text)).to eq(['Respuesta 2'])
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

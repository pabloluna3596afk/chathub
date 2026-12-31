require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# What is recorded when the model fails, and transient errors with retry.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'model failures from the WhatsApp webhook' do
  let(:failure) do
    { 'response' => 'conversation_handoff', 'error' => true, 'error_transient' => false, 'error_reason' => 'openai_error',
      'handoff_tool_called' => false }
  end

  before { captain_whatsapp_setup }

  it 'a model error is not hidden: the note, the source and the category say it was a generation failure and a person takes over' do
    use_fake_model { |_history, _call| failure }
    customer_writes('Hola, ¿tienen turno hoy?')
    run_queued_jobs

    note = gx_conversation.messages.where(private: true).order(:id).last
    expect(gx_conversation).to be_open
    expect(note.content).to eq(I18n.t('captain.notes.handoff_generation_failure', assistant: gx_assistant.name, locale: 'es'))
    expect(note.content_attributes['captain_handoff']).to include('source' => 'generation_failure')
    expect(meta_sends.pluck(:text)).to eq([I18n.t('conversations.captain.handoff', locale: 'es')])
  end

  it 'a transient error is retried twice and the customer is answered when the model recovers' do
    use_fake_model { |_history, call| call < 3 ? failure.merge('error_transient' => true) : 'Sí, hay turno a las 4.' }
    customer_writes('Hola, ¿tienen turno hoy?')
    run_queued_jobs(limit: 15)

    expect(gx_model.calls.size).to eq(3)
    expect(meta_sends.pluck(:text)).to eq(['Sí, hay turno a las 4.'])
    expect(gx_conversation).to be_pending
  end

  it 'a transient error that never recovers ends with a person after three tries, not with silence' do
    use_fake_model { |_history, _call| failure.merge('error_transient' => true) }
    customer_writes('Hola, ¿tienen turno hoy?')
    run_queued_jobs(limit: 15)

    expect(gx_model.calls.size).to eq(3)
    expect(gx_conversation).to be_open
    expect(meta_sends.size).to eq(1)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

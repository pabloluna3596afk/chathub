require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# When Captain hands over a conversation in the same turn in which it wrote an answer, the customer receives that
# answer and the handoff phrase in one message.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'handoff with a written answer' do
  let(:handoff_text) { I18n.t('conversations.captain.handoff', locale: 'es') }

  before { captain_whatsapp_setup }

  it 'delivers the written answer together with the handoff, in one message' do
    use_fake_model { |_history, _call| model_hands_off('El corte cuesta 15 dólares. Te paso con una persona para la cita.') }
    customer_writes('¿Cuánto cuesta el corte? Y quiero hablar con alguien para una cita')
    run_queued_jobs

    expect(gx_conversation).to be_open
    expect(meta_sends.pluck(:text)).to eq(["El corte cuesta 15 dólares. Te paso con una persona para la cita.\n\n#{handoff_text}"])
  end

  it 'sends only the handoff phrase when the assistant wrote nothing' do
    use_fake_model { |_history, _call| model_hands_off('') }
    customer_writes('Quiero hablar con alguien')
    run_queued_jobs

    expect(gx_conversation).to be_open
    expect(meta_sends.pluck(:text)).to eq([handoff_text])
  end

  it 'never sends the internal handoff marker' do
    use_fake_model { |_history, _call| model_hands_off('conversation_handoff') }
    customer_writes('Quiero hablar con alguien')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq([handoff_text])
  end

  it 'puts the answer in front of the out-of-office message when the office is closed' do
    gx_inbox.update!(working_hours_enabled: true, out_of_office_message: 'Hoy no atendemos.')
    gx_inbox.working_hours.each { |hours| hours.update!(closed_all_day: true, open_all_day: false) }
    use_fake_model { |_history, _call| model_hands_off('El corte cuesta 15 dólares.') }
    customer_writes('¿Cuánto cuesta el corte? Quiero una persona')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq(["El corte cuesta 15 dólares.\n\nHoy no atendemos."])
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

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
    expect(meta_sends.pluck(:text)).to eq(["El corte cuesta 15 dólares.\n\n#{handoff_text}"])
  end

  it 'does not repeat the handoff: the text the model writes after the call is never sent' do
    use_fake_model { |_history, _call| model_hands_off('', final_text: 'Ya pasé tu caso al equipo, te escribirán pronto.') }
    customer_writes('Quiero hablar con alguien')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq([handoff_text])
  end

  it 'sends the customer_reply with the notice in one message, and only the reply when it also fits the limit' do
    use_fake_model { |_history, _call| model_hands_off('Perdona la demora.', final_text: 'Ya pasé tu caso al equipo.') }
    customer_writes('Quiero hablar con alguien')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq(["Perdona la demora.\n\n#{handoff_text}"])
  end

  it 'takes the questions and the transfer announcements out of the customer_reply, keeping the apology and the answer' do
    use_fake_model do |_history, _call|
      model_hands_off('Perdona la demora. El corte cuesta 15 dólares. ¿Quieres que te comunique con un agente? Te paso con el equipo.')
    end
    customer_writes('Quiero hablar con alguien')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq(["Perdona la demora. El corte cuesta 15 dólares.\n\n#{handoff_text}"])
  end

  it 'sends only the notice when the customer_reply was nothing but a question or an announcement' do
    use_fake_model { |_history, _call| model_hands_off('¿Quieres que te comunique con un agente? I will connect you with a human.') }
    customer_writes('Quiero hablar con alguien')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq([handoff_text])
  end

  it 'drops the customer_reply when the customer wrote again before it was delivered' do
    use_fake_model do |_history, _call|
      reply = model_hands_off('Respuesta que ya quedó vieja.')
      customer_writes('Una cosa más')
      reply
    end
    customer_writes('Quiero hablar con alguien')
    run_queued_jobs

    expect(meta_sends.pluck(:text).join).not_to include('Respuesta que ya quedó vieja.')
  end

  it 'keeps the customer_reply when the handoff itself fails' do
    use_fake_model do |_history, _call|
      state = { conversation: { id: gx_conversation.id }, responding_to_message_id: gx_conversation.messages.incoming.maximum(:id) }
      context = Struct.new(:state).new(state)
      tool = Captain::Tools::HandoffTool.new(gx_assistant)
      allow(tool).to receive(:trigger_handoff).and_raise(StandardError, 'boom')
      tool.perform(context, reason_category: 'customer_request', customer_reply: 'El corte cuesta 15 dólares.')
      { 'response' => '', 'handoff_tool_called' => true }
    end
    customer_writes('¿Cuánto cuesta el corte? Quiero una persona')
    run_queued_jobs

    expect(Captain::Conversation::HandoffReply.take(gx_conversation, responding_to: gx_conversation.messages.incoming.maximum(:id))).to be_nil
    expect(meta_sends.pluck(:text).join).to include('El corte cuesta 15 dólares.')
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

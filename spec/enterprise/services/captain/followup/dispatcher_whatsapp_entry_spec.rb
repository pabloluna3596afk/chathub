require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# the inactivity follow-up as the customer lives it on WhatsApp, with the clock moved.
RSpec.describe Captain::Followup::Dispatcher, 'from the WhatsApp webhook' do
  let(:followup) { { 'inactivity_after_minutes' => 10, 'max_nudges' => 2 } }

  def tick(after)
    travel(after)
    described_class.new(now: Time.current).perform
    run_queued_jobs
  end

  def nudges_sent = meta_sends.count { |send| send[:type] == 'interactive' }

  before do
    captain_whatsapp_setup(assistant_config: { 'followup' => followup, 'auto_resolve_after' => 30 })
    use_fake_model { |_history, call| "Respuesta #{call}" }
    customer_writes('Hola, quiero saber el precio')
    run_queued_jobs
  end

  it 'with two nudges allowed sends exactly two, at their time, and closes after the last' do
    tick(5.minutes)
    expect(nudges_sent).to eq(0)
    tick(6.minutes)
    expect(nudges_sent).to eq(1)
    tick(11.minutes)
    expect(nudges_sent).to eq(2)
    tick(11.minutes)
    tick(40.minutes)

    expect(nudges_sent).to eq(2)
    expect(gx_conversation).to be_resolved
  end

  it 'with zero nudges sends none and never closes through the follow-up' do
    gx_assistant.update!(config: gx_assistant.config.merge('followup' => followup.merge('max_nudges' => 0)))
    tick(15.minutes)
    tick(3.hours)

    expect(nudges_sent).to eq(0)
    expect(gx_conversation).to be_pending
  end

  it 'a customer who answers right after the nudge restarts the count and is not closed' do
    tick(11.minutes)
    expect(nudges_sent).to eq(1)
    customer_writes('Sí, sigo aquí')
    run_queued_jobs
    tick(5.minutes)

    expect(nudges_sent).to eq(1)
    expect(gx_conversation).to be_pending
    expect(public_replies.where.not(content: [nil, '']).pluck(:content).last).to eq('Respuesta 2')
  end

  it 'never closes a conversation whose last message is the customer\'s' do
    customer_writes('¿Y entonces?')
    clear_enqueued_jobs
    tick(2.hours)
    tick(5.hours)

    expect(gx_conversation).not_to be_resolved
  end

  it 'a nudge goes out at 23:59 of the window and none at 24:01 (it closes silently instead)' do
    started = Time.current
    travel_to(started + 23.hours + 59.minutes) { described_class.new(now: Time.current).perform }
    run_queued_jobs
    expect(nudges_sent).to eq(1)

    meta_sends.clear
    travel_to(started + 24.hours + 1.minute) { described_class.new(now: Time.current).perform }
    run_queued_jobs
    expect(nudges_sent).to eq(0)
  end

  it 'with the completion signal on, a customer who taps "Ya no, gracias" gets no second nudge after the goodbye' do
    gx_assistant.update!(config: gx_assistant.config.merge('completion_signal_enabled' => true, 'auto_resolve_mode' => 'evaluated'))
    tick(11.minutes)
    buttons = meta_sends.find { |send| send[:type] == 'interactive' }[:raw].dig('interactive', 'action', 'buttons')
    stop = buttons.find { |button| button.dig('reply', 'title') == 'Ya no, gracias' }
    expect(buttons.size).to eq(2)

    goodbye = { 'response' => 'Entendido, aquí estaré cuando quieras.', 'expects_customer_reply' => false, 'probable_complete' => true }
    use_fake_model { |_history, _call| goodbye }
    reply = { id: stop.dig('reply', 'id'), title: 'Ya no, gracias' }
    whatsapp_incoming({ type: 'interactive', interactive: { type: 'button_reply', button_reply: reply } })
    run_queued_jobs
    expect(gx_model.calls.last.to_s).to include('Ya no, gracias')

    meta_sends.clear
    tick(15.minutes)
    expect(nudges_sent).to eq(0)
  end

  it 'with the closing turned off the conversation is nudged but never closed, however long it waits' do
    gx_assistant.update!(config: gx_assistant.config.merge('auto_resolve_mode' => 'disabled'))
    tick(11.minutes)
    tick(11.minutes)
    tick(3.hours)
    tick(30.hours)

    expect(nudges_sent).to eq(2)
    expect(gx_conversation).to be_pending
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

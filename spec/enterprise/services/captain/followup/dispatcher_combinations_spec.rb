require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# VALORES, mandatory combinations: no nudges + closing off; 30 s wait + nudge at 5 minutes.
RSpec.describe Captain::Followup::Dispatcher, 'combinations from the WhatsApp webhook' do
  def tick(after)
    travel(after)
    described_class.new(now: Time.current).perform
    run_queued_jobs
  end

  def nudges_sent = meta_sends.count { |send| send[:type] == 'interactive' }

  it 'zero nudges with the closing off: the chat is never touched, however long it waits' do
    captain_whatsapp_setup(assistant_config: { 'followup' => { 'inactivity_after_minutes' => 5, 'max_nudges' => 0 },
                                               'auto_resolve_mode' => 'disabled' })
    use_fake_model { |_history, call| "Respuesta #{call}" }
    customer_writes('Hola')
    run_queued_jobs
    tick(10.minutes)
    tick(2.days)

    expect(meta_sends.size).to eq(1)
    expect(gx_conversation).to be_pending
  end

  it 'a 30 s wait before answering with a nudge at 5 minutes: no nudge while the answer waits, one nudge 5 minutes after it' do
    captain_whatsapp_setup(assistant_config: { 'reply_delay_seconds' => 30, 'followup' => { 'inactivity_after_minutes' => 5, 'max_nudges' => 1 } })
    use_fake_model { |_history, call| "Respuesta #{call}" }
    customer_writes('Hola')
    travel(6.minutes)
    described_class.new(now: Time.current).perform
    expect(nudges_sent).to eq(0)

    run_queued_jobs
    expect(meta_sends.pluck(:text)).to eq(['Respuesta 1'])
    tick(4.minutes)
    expect(nudges_sent).to eq(0)
    tick(2.minutes)
    expect(nudges_sent).to eq(1)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

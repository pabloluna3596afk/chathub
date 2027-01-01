require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# VALORES "Horario en que responde": always, only inside the business hours, only outside them; and who has the chat when Captain stays silent.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'reply hours from the WhatsApp webhook' do
  def office(open:)
    gx_inbox.update!(working_hours_enabled: true)
    gx_inbox.working_hours.each { |hours| hours.update!(closed_all_day: !open, open_all_day: open) }
  end

  def run_with(window, open:)
    captain_whatsapp_setup(assistant_config: { 'response_window' => window })
    use_fake_model { |_history, _call| 'Hola, ¿en qué te ayudo?' }
    office(open: open)
    customer_writes('Hola')
    run_queued_jobs
  end

  [['always', true, true], ['always', false, true], ['business_hours', true, true], ['business_hours', false, false],
   ['outside_business_hours', false, true], ['outside_business_hours', true, false]].each do |window, open, answers|
    it "#{window} with the office #{open ? 'open' : 'closed'}: Captain #{answers ? 'answers' : 'stays silent'}" do
      run_with(window, open: open)

      expect(meta_sends.size).to eq(answers ? 1 : 0)
    end
  end

  it 'when Captain stays silent because of the hours, the chat is not left pending with nobody' do
    run_with('business_hours', open: false)

    expect(gx_conversation).to be_open
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

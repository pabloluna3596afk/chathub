require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# The handoff seen from the customer's WhatsApp.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'handoff from the WhatsApp webhook' do
  def close_the_office(message: nil)
    gx_inbox.update!(working_hours_enabled: true, out_of_office_message: message)
    gx_inbox.working_hours.each { |hours| hours.update!(closed_all_day: true, open_all_day: false) }
  end

  before do
    captain_whatsapp_setup
    use_fake_model { |_history, _call| model_hands_off('') }
  end

  it 'out of hours with an out-of-office message the customer gets exactly that one message' do
    close_the_office(message: 'Hoy no atendemos. Te escribimos mañana.')
    customer_writes('Quiero hablar con una persona')
    run_queued_jobs

    expect(gx_conversation).to be_open
    expect(gx_conversation.assignee_id).to be_nil
    expect(meta_sends.pluck(:text)).to eq(['Hoy no atendemos. Te escribimos mañana.'])
  end

  it 'out of hours with no out-of-office message the customer still gets the handoff message' do
    close_the_office(message: nil)
    customer_writes('Quiero hablar con una persona')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq([I18n.t('conversations.captain.handoff', locale: 'es')])
  end

  it 'nobody online and an empty team still hands over with one message and a private note' do
    team = create(:team, account: gx_account, allow_auto_assign: true)
    gx_assistant.update!(config: gx_assistant.config.merge('handoff_routing' => { 'new' => { 'mode' => 'team', 'team_id' => team.id } }))
    customer_writes('Quiero hablar con una persona')
    run_queued_jobs

    expect(gx_conversation).to be_open
    expect(meta_sends.size).to eq(1)
    expect(gx_conversation.messages.where(private: true)).to be_present
  end

  it 'after the handoff Captain does not answer the next customer messages' do
    customer_writes('Quiero hablar con una persona')
    run_queued_jobs
    customer_writes('¿Hola? ¿alguien?')
    run_queued_jobs

    expect(gx_model.calls.size).to eq(1)
    expect(meta_sends.size).to eq(1)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

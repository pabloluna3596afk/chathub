require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# the team side of the handoff, seen from the customer's WhatsApp.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'team and automations from the WhatsApp webhook' do
  let(:agent) { create(:user, account: gx_account, role: :agent) }

  before do
    captain_whatsapp_setup
    create(:inbox_member, inbox: gx_inbox, user: agent)
  end

  it 'after a person gives the chat back to Captain, Captain answers the next message and reads what the person wrote' do
    use_fake_model { |_history, _call| model_hands_off('') }
    customer_writes('Quiero hablar con una persona')
    run_queued_jobs
    gx_conversation.update!(assignee: agent)
    gx_conversation.messages.create!(account_id: gx_account.id, inbox_id: gx_inbox.id, message_type: :outgoing, sender: agent,
                                     content: 'Te llamo mañana a las 10.')
    gx_conversation.update!(assignee: nil, ai_assignee: gx_assistant, status: :pending)
    use_fake_model { |_history, _call| 'Claro, sigo yo.' }
    meta_sends.clear
    travel(5.minutes)
    customer_writes('¿A qué hora era?')
    run_queued_jobs

    expect(meta_sends.pluck(:text).last).to eq('Claro, sigo yo.')
    expect(gx_model.calls.last.to_json).to include('Te llamo mañana a las 10.')
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# disconnecting or deleting the assistant while chats are open leaves no chat without an owner.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'when the assistant is disconnected with open chats' do
  before do
    captain_whatsapp_setup
    use_fake_model { |_history, _call| 'Hola, ¿en qué te ayudo?' }
    customer_writes('Hola')
    run_queued_jobs
    meta_sends.clear
  end

  def owner_state
    conversation = gx_conversation.reload
    { status: conversation.status, ai: conversation.ai_assignee_type, human: conversation.assignee_id }
  end

  it 'disconnecting the inbox hands the chat to the team as soon as the customer writes again' do
    CaptainInbox.find_by!(inbox: gx_inbox).destroy!

    travel(5.minutes)
    customer_writes('¿Hola? ¿alguien me atiende?')
    run_queued_jobs
    expect(owner_state).to include(status: 'open', ai: nil)
    expect(gx_conversation.messages.exists?(private: true)).to be(true)
  end

  it 'deleting the assistant hands the chat to the team as soon as the customer writes again' do
    gx_assistant.destroy!

    travel(5.minutes)
    customer_writes('¿Hola? ¿alguien me atiende?')
    run_queued_jobs
    expect(owner_state).to include(status: 'open', ai: nil)
    expect(gx_conversation.messages.exists?(private: true)).to be(true)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

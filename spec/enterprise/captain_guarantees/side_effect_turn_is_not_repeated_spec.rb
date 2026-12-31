require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# A turn in which a tool already changed something (an order, a booking) must never run again, whatever brings it
# back: a retry after a failed answer, the silence watchdog or the rescue of conversations whose assistant was replaced.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'turn with a side effect' do
  before { captain_whatsapp_setup }

  it 'does not retry after a tool saved something and the model then failed with a transient error' do
    use_fake_model do |_history, _call|
      Captain::Assistant::TransientErrors.mark_side_effect!(gx_conversation.id)
      # What the runner does with the error: it is retryable only when no tool changed anything (TransientErrors.retryable?).
      transient = Captain::Assistant::TransientErrors.retryable?(Faraday::TimeoutError.new('timeout'), gx_conversation.id)
      { 'response' => 'conversation_handoff', 'error' => true, 'error_transient' => transient, 'error_reason' => 'faraday_timeout_error' }
    end
    customer_writes('Quiero pedir una pizza')
    run_queued_jobs(limit: 15)

    expect(gx_model.calls.size).to eq(1)
    expect(gx_conversation).to be_open
    expect(meta_sends.size).to eq(1)
  end

  it 'does not run the turn again when the conversation is rescued after the assistant was replaced' do
    use_fake_model { |_history, _call| 'Listo, tu pedido quedó registrado.' }
    customer_writes('Quiero pedir una pizza')
    message = gx_conversation.messages.incoming.last
    Captain::Assistant::TransientErrors.mark_message_side_effect!(message.id)
    enqueued_jobs.clear
    successor = create(:captain_assistant, account: gx_account)
    CaptainInbox.where(inbox: gx_inbox).delete_all
    create(:captain_inbox, captain_assistant: successor, inbox: gx_inbox)

    Captain::Conversation::OrphanRescue.new(gx_conversation.reload).perform

    expect(enqueued_jobs.pluck('job_class')).not_to include(described_class.name)
    expect(gx_conversation.reload).to be_open
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

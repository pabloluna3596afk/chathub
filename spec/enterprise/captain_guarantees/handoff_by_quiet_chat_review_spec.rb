require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

# Same silence from another door: the review of quiet chats hands a conversation to the team and, unlike the reply job,
# passes no fallback to the handoff message. An assistant created without a custom handoff message tells the customer nothing.
RSpec.describe Captain::InboxPendingConversationsResolutionJob, 'handoff by the review of quiet chats' do
  before do
    captain_whatsapp_setup(assistant_config: { 'auto_resolve_mode' => 'evaluated', 'auto_resolve_after' => 30 })
    gx_account.enable_features!(:captain_tasks)
    use_fake_model { |_history, _call| { 'response' => 'No hacemos descuentos.', 'expects_customer_reply' => false } }
  end

  it 'tells the customer that a person takes over, also when no custom handoff message was written' do
    customer_writes('¿Me haces un descuento?')
    run_queued_jobs
    travel(2.hours)
    verdict = { complete: false, reason: 'pendiente', expects_customer_reply: false, customer_confirmed: false }
    allow(Captain::ConversationCompletionService).to receive(:new).and_return(instance_double(Captain::ConversationCompletionService,
                                                                                              perform: verdict))

    described_class.perform_now(Inbox.find(gx_inbox.id))
    run_queued_jobs

    expect(gx_conversation).to be_open
    expect(meta_sends.size).to eq(2)
  end

  it 'sends nothing once the 24 hour window is closed, but still hands the conversation over' do
    customer_writes('¿Me haces un descuento?')
    run_queued_jobs
    travel(26.hours)
    verdict = { complete: false, reason: 'pendiente', expects_customer_reply: false, customer_confirmed: false }
    allow(Captain::ConversationCompletionService).to receive(:new).and_return(instance_double(Captain::ConversationCompletionService,
                                                                                              perform: verdict))

    described_class.perform_now(Inbox.find(gx_inbox.id))
    run_queued_jobs

    expect(gx_conversation).to be_open
    expect(meta_sends.size).to eq(1)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

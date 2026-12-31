require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# A refusal that is the right answer («no hacemos descuentos») should not end with a person being called into a
# conversation the customer already understood. The instructions of the inactivity review say the opposite.
RSpec.describe Captain::InboxPendingConversationsResolutionJob, 'review of a correct refusal' do
  let(:review_prompt) { Rails.root.join('enterprise/lib/captain/prompts/conversation_completion.liquid').read }

  it 'does not treat a clearly explained refusal as an unmet request' do
    incomplete_section = review_prompt[/A conversation is INCOMPLETE.*?Do NOT treat/m]

    expect(incomplete_section).not_to match(/couldn't do[^\n]*need is unmet/)
  end

  context 'when the review says a refused request is incomplete' do
    before do
      captain_whatsapp_setup(assistant_config: { 'auto_resolve_mode' => 'evaluated', 'auto_resolve_after' => 30,
                                                 'handoff_message' => 'Te paso con una persona del equipo.' })
      gx_account.enable_features!(:captain_tasks)
      use_fake_model { |_history, _call| { 'response' => 'No hacemos descuentos.', 'expects_customer_reply' => false } }
    end

    it 'calls a person in with the handoff message (what the customer lives through today)' do
      customer_writes('¿Me haces un descuento?')
      run_queued_jobs
      travel(2.hours)
      verdict = { complete: false, reason: 'el cliente pidió algo que no se pudo dar', expects_customer_reply: false, customer_confirmed: false }
      allow(Captain::ConversationCompletionService).to receive(:new).and_return(instance_double(Captain::ConversationCompletionService,
                                                                                                perform: verdict))

      described_class.perform_now(Inbox.find(gx_inbox.id))
      run_queued_jobs

      expect(gx_conversation).to be_open
      expect(meta_sends.pluck(:text).last).to eq('Te paso con una persona del equipo.')
    end
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

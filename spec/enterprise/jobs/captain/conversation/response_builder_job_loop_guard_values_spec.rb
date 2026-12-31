require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# VALORES "Freno de bucles": minimum (4 in 30 s), factory (4 in 180 s) and maximum (20 in 300 s) as a customer who only says thanks lives them.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'loop guard values from the WhatsApp webhook' do
  let(:reviewer) { instance_double(Captain::ConversationCompletionService, perform: { complete: true, reason: 'Done' }) }

  def courtesy_chat(replies:, window:, gap:, messages:)
    captain_whatsapp_setup(assistant_config: { 'loop_guard_replies' => replies, 'loop_guard_window_seconds' => window,
                                               'max_replies_per_conversation' => 0 })
    allow(Captain::ConversationCompletionService).to receive(:new).and_return(reviewer)
    courtesy = { 'response' => 'De nada', 'probable_complete' => true, 'expects_customer_reply' => false }
    use_fake_model { |_history, _call| courtesy }
    messages.times do
      travel(gap.seconds)
      customer_writes('Gracias')
      run_queued_jobs
    end
  end

  {
    'minimum (4 in 30 s)' => { replies: 4, window: 30, gap: 7, messages: 5, trips: true },
    'minimum, a slower customer (4 in 30 s, 12 s apart)' => { replies: 4, window: 30, gap: 12, messages: 5, trips: false },
    'factory (4 in 180 s)' => { replies: 4, window: 180, gap: 40, messages: 5, trips: true },
    'maximum (20 in 300 s)' => { replies: 20, window: 300, gap: 13, messages: 21, trips: true },
    'maximum, a slower customer (20 in 300 s, 16 s apart)' => { replies: 20, window: 300, gap: 16, messages: 21, trips: false }
  }.each do |label, values|
    it "#{label}: #{values[:trips] ? 'stops the thanks loop and closes the chat' : 'lets the conversation go on'}" do
      courtesy_chat(**values.except(:trips))

      if values[:trips]
        expect(gx_conversation).to be_resolved
        expect(reviewer).to have_received(:perform).once
      else
        expect(reviewer).not_to have_received(:perform)
        expect(gx_conversation).not_to be_resolved
      end
    end
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

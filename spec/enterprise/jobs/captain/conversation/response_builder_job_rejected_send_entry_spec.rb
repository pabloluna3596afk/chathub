require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# WhatsApp refuses the answer (for example the 24 h window closed): it must not count as answered.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'when WhatsApp rejects the answer' do
  before do
    captain_whatsapp_setup
    use_fake_model { |_history, call| "Respuesta #{call}" }
    stub_request(:post, %r{graph\.facebook\.com/.*/messages})
      .to_return(status: 400, body: { error: { message: 'Re-engagement message', code: 131_047 } }.to_json,
                 headers: { 'Content-Type' => 'application/json' })
    customer_writes('Hola, ¿tienen turno?')
    run_queued_jobs
  end

  it 'a refused answer is recorded as failed, so the team can see it' do
    reply = public_replies.last

    expect(reply).to be_present
    expect(reply.status).to eq('failed')
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

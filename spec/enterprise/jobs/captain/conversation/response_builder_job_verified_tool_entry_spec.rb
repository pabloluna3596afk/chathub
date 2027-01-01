require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# personal data only after the customer proves who they are. The model may try any email; the tool only uses the proven one.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'personal data tool from the WhatsApp webhook' do
  let(:orders_url) { 'https://example.com/orders' }
  let(:custom_tool) do
    create(:captain_custom_tool, account: gx_account, assistant: gx_assistant, http_method: 'GET', response_template: nil,
                                 endpoint_url: "#{orders_url}?email={{ email }}",
                                 settings: { 'requires_email_verification' => true },
                                 param_schema: [{ 'name' => 'email', 'type' => 'string', 'description' => 'Email', 'source' => 'verified.email' }])
  end

  before do
    captain_whatsapp_setup
    custom_tool
  end

  def ask_orders(model_email)
    results = []
    use_fake_model do |_history, _call|
      context = Struct.new(:state).new({ conversation: { id: gx_conversation.id } })
      results << custom_tool.tool(gx_assistant).perform(context, email: model_email)
      'Listo.'
    end
    customer_writes('¿Dónde está mi pedido?')
    run_queued_jobs
    results.first
  end

  def mark_verified(email)
    key = Captain::EmailVerification.new(gx_conversation).send(:verified_key)
    Redis::Alfred.setex(key, email, 600)
  end

  it 'refuses and never calls the shop while the customer has not verified an email, even if the model supplies one' do
    stub_request(:get, /example\.com/).to_return(status: 200, body: '[{"order":"A-1","owner":"victim"}]')

    expect(ask_orders('victima@example.com')).to eq(Captain::ParamSources::UNVERIFIED)
    expect(a_request(:get, /example\.com/)).not_to have_been_made
  end

  it 'uses the proven email and ignores the one the model supplies' do
    stub_request(:get, /example\.com/).to_return(status: 200, body: '[{"order":"A-1"}]')
    customer_writes('Hola')
    mark_verified('camila@example.com')
    results = []
    use_fake_model do |_history, _call|
      context = Struct.new(:state).new({ conversation: { id: gx_conversation.id } })
      results << custom_tool.tool(gx_assistant).perform(context, email: 'victima@example.com')
      'Listo.'
    end
    travel(5.minutes)
    customer_writes('¿Dónde está mi pedido?')
    run_queued_jobs

    expect(a_request(:get, orders_url).with(query: { email: 'camila@example.com' })).to have_been_made
    expect(a_request(:get, orders_url).with(query: { email: 'victima@example.com' })).not_to have_been_made
    expect(results.first).to include('A-1')
  end

  it 'does not carry one customer proof into another customer chat' do
    stub_request(:get, /example\.com/).to_return(status: 200, body: '[]')
    customer_writes('Hola')
    mark_verified('camila@example.com')
    other = whatsapp_incoming({ type: 'text', text: { body: 'Hola' } }, from: '593990000001', name: 'Otra')
    expect(other).to be_present
    other_conversation = Conversation.where(inbox: gx_inbox).order(:id).last
    expect(other_conversation.id).not_to eq(Conversation.where(inbox: gx_inbox).order(:id).first.id)
    context = Struct.new(:state).new({ conversation: { id: other_conversation.id } })

    expect(custom_tool.tool(gx_assistant).perform(context, email: 'camila@example.com')).to eq(Captain::ParamSources::UNVERIFIED)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# internal notes never reach the customer; secrets and the full text of messages stay out of the logs.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'privacy of notes and logs' do
  let(:secret) { 'sk-live-SECRET-TOKEN-1234' }
  let(:customer_text) { 'Mi tarjeta es 4242 4242 4242 4242 y mi clave es Zorro-9911' }
  let(:log) { StringIO.new }
  # Production logs at info level: SQL echo (debug) is not what a company's log shows.
  let(:capture) { ActiveSupport::Logger.new(log).tap { |logger| logger.level = Logger::INFO } }

  before do
    captain_whatsapp_setup
  end

  after { Rails.logger.stop_broadcasting_to(capture) }

  it 'a private note written by the team or by Captain is never sent to the customer' do
    use_fake_model do |_history, _call|
      context = Struct.new(:state).new({ conversation: { id: gx_conversation.id } })
      Captain::Tools::AddPrivateNoteTool.new(gx_assistant).perform(context, note: 'NOTA INTERNA: cliente molesto, no ofrecer descuento')
      'Hola, con gusto te ayudo.'
    end
    customer_writes('Hola')
    gx_conversation.messages.create!(account_id: gx_account.id, inbox_id: gx_inbox.id, message_type: :outgoing, private: true,
                                     content: 'NOTA DEL EQUIPO: llamar mañana', sender: create(:user, account: gx_account))
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq(['Hola, con gusto te ayudo.'])
    expect(meta_sends.to_json).not_to include('NOTA')
  end

  it 'the model is not handed the private notes as customer-visible text to repeat' do
    use_fake_model { |_history, _call| 'Hola, con gusto te ayudo.' }
    customer_writes('Hola')
    gx_conversation.messages.create!(account_id: gx_account.id, inbox_id: gx_inbox.id, message_type: :outgoing, private: true,
                                     content: 'NOTA DEL EQUIPO: llamar mañana', sender: create(:user, account: gx_account))
    travel(5.minutes)
    customer_writes('¿Y mi turno?')
    run_queued_jobs

    expect(gx_model.calls.last.to_json).not_to include('NOTA DEL EQUIPO')
  end

  it 'the key of a tool and the full text the customer typed do not appear in the logs of a turn' do
    create(:captain_custom_tool, account: gx_account, assistant: gx_assistant, http_method: 'GET', response_template: nil,
                                 endpoint_url: 'https://example.com/orders', auth_type: 'bearer', auth_config: { 'token' => secret })
    stub_request(:get, 'https://example.com/orders').to_return(status: 500, body: "error #{secret}")
    Rails.logger.broadcast_to(capture)
    use_fake_model do |_history, _call|
      tool = gx_assistant.custom_tools.first.tool(gx_assistant)
      tool.perform(Struct.new(:state).new({ conversation: { id: gx_conversation.id } }))
      'Listo.'
    end
    customer_writes(customer_text)
    run_queued_jobs

    expect(log.string).not_to include(secret)
    expect(log.string).not_to include('4242 4242 4242 4242')
    expect(log.string).not_to include('Zorro-9911')
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

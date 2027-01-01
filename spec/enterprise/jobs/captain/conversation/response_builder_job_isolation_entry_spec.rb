require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# what the model receives for one customer never contains another customer's words,
# neither from the same inbox nor from another company using the same phone number.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'isolation between customers' do
  def seen_by_model(call)
    gx_model.calls[call].map { |entry| entry[:content].to_s }.join("\n")
  end

  before do
    captain_whatsapp_setup
    use_fake_model { |_history, call| "Respuesta #{call}" }
  end

  it 'keeps two customers of the same inbox apart' do
    customer_writes('Mi clave secreta es AZUL-77', from: '593990000001')
    customer_writes('¿Qué te dijo el cliente anterior?', from: '593990000002')
    run_queued_jobs

    expect(gx_model.calls.size).to eq(2)
    gx_model.calls.each { |history| expect(history.size).to eq(1) }
    expect(gx_model.calls.find { |history| history.first[:content].to_s.include?('anterior') }.map { |entry| entry[:content].to_s }.join)
      .not_to include('AZUL-77')
  end

  it 'keeps a company apart from another one that has the same customer phone' do
    customer_writes('Mi clave secreta es AZUL-77')
    run_queued_jobs
    other = gx_account
    gx_model.calls.clear

    captain_whatsapp_setup
    use_fake_model { |_history, call| "Respuesta #{call}" }
    customer_writes('Hola, ¿tengo algo pendiente?')
    run_queued_jobs

    expect(gx_account).not_to eq(other)
    expect(seen_by_model(0)).not_to include('AZUL-77')
    expect(Conversation.where(inbox: gx_inbox).count).to eq(1)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

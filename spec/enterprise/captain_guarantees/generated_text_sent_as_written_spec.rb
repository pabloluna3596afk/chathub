require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# Text the assistant generates goes out exactly as written; only text a person wrote is resolved as a template.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'generated text' do
  before { captain_whatsapp_setup(assistant_config: { 'feature_contact_attributes' => true }) }

  it 'sends a reply containing variable markers as written' do
    text = 'Referencia {{ contact.email }} {% assign sample = 7 %}'
    use_fake_model { |_history, _call| text }
    customer_writes('Consulta')
    gx_conversation.contact.update!(email: 'customer@example.com')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq([text])
  end

  it 'sends a reply with an unclosed marker as written' do
    use_fake_model { |_history, _call| 'Mira {{ esto' }
    customer_writes('Consulta')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq(['Mira {{ esto'])
  end

  it 'does not print a contact field through a marker in the reply' do
    customer_writes('Consulta')
    gx_conversation.contact.update!(custom_attributes: { 'captain_reference' => 'HIDDEN-VALUE' })
    use_fake_model { |_history, _call| 'Referencia {{ contact.custom_attribute.captain_reference }}' }
    run_queued_jobs

    expect(meta_sends.pluck(:text).join).not_to include('HIDDEN-VALUE')
  end

  it 'resolves the written handoff message and keeps the generated answer as written' do
    gx_assistant.update!(config: gx_assistant.config.merge('handoff_message' => 'Gracias {{ contact.first_name }}, te atiende una persona.'))
    use_fake_model { |_history, _call| model_hands_off('Tu dato: {{ contact.email }}.') }
    customer_writes('Quiero una persona')
    gx_conversation.contact.update!(name: 'Camila', email: 'customer@example.com')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq(['Tu dato: {{ contact.email }}.' \
                                           "\n\nGracias Camila, te atiende una persona."])
  end

  it 'resolves the written out-of-office message and keeps the generated answer as written' do
    gx_inbox.update!(working_hours_enabled: true, out_of_office_message: 'Hola {{ contact.first_name }}, hoy no atendemos.')
    gx_inbox.working_hours.each { |hours| hours.update!(closed_all_day: true, open_all_day: false) }
    use_fake_model { |_history, _call| model_hands_off('Dato: {{ contact.email }}.') }
    customer_writes('Quiero una persona')
    gx_conversation.contact.update!(name: 'Camila', email: 'customer@example.com')
    run_queued_jobs

    expect(meta_sends.pluck(:text)).to eq(["Dato: {{ contact.email }}.\n\nHola Camila, hoy no atendemos."])
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

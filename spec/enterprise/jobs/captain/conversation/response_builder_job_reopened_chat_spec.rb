require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# A chat a person attended and resolved: when the customer writes again, Captain answers by
# design as a fresh episode, remembers who the previous person was (for the next handoff) and sees the person's words
# marked as theirs.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'reopened chat of a person' do
  let(:person) { create(:user, account: gx_account, role: :agent) }
  let(:person_chat) { gx_conversation }

  before do
    captain_whatsapp_setup
    gx_inbox.update!(lock_to_single_conversation: true)
    use_fake_model { |_history, call| "Respuesta #{call}" }
    customer_writes('Hola, necesito ayuda con mi pedido')
    run_queued_jobs
    person_chat.update!(assignee: person, status: :open)
    create(:message, conversation: person_chat, account: gx_account, inbox: gx_inbox, message_type: :outgoing, sender: person,
                     content: 'Ya revisé su pedido, sale mañana.')
    person_chat.update!(status: :resolved)
    run_queued_jobs
    meta_sends.clear
    gx_model.calls.clear
  end

  it 'the customer writing again after the person resolved the chat: Captain answers once, in a fresh episode' do
    customer_writes('Gracias, y una pregunta más: ¿cambian la dirección?')
    run_queued_jobs

    expect(gx_model.calls.size).to be <= 1
    expect(meta_sends.size).to be <= 1
    expect(gx_conversation.reload.additional_attributes['captain_reopened_at']).to be_present
    expect(gx_conversation.additional_attributes['captain_previous_assignee_id']).to eq(person.id)
  end

  it 'the model sees the person\'s earlier words marked as theirs, not as Captain\'s' do
    customer_writes('Gracias, y una pregunta más: ¿cambian la dirección?')
    run_queued_jobs

    history = gx_model.calls.last.to_a.map { |entry| entry[:content].to_s }.join("\n")
    expect(history).to include('[Human agent]')
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

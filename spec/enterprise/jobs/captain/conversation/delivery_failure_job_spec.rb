require 'rails_helper'

RSpec.describe Captain::Conversation::DeliveryFailureJob do
  before do
    captain_whatsapp_setup
    use_fake_model { |_history, call| "Respuesta #{call}" }
  end

  def refuse_sends
    stub_request(:post, %r{graph\.facebook\.com/.*/messages})
      .to_return(status: 400, body: { error: { message: '(#131047) Re-engagement message', code: 131_047 } }.to_json,
                 headers: { 'Content-Type' => 'application/json' })
  end

  def private_notes
    gx_conversation.messages.reload.where(private: true).pluck(:content)
  end

  def captain_message(content, **attributes)
    gx_conversation.messages.create!(
      message_type: :outgoing, account_id: gx_account.id, inbox_id: gx_inbox.id, sender: gx_assistant, content: content, **attributes
    )
  end

  context 'when WhatsApp refuses the answer to the customer' do
    before do
      refuse_sends
      customer_writes('Hola, ¿tienen turno?')
      run_queued_jobs
    end

    it 'passes the chat to the team with a note that says it was not delivered and why' do
      expect(gx_conversation.reload).to be_open
      expect(gx_conversation.ai_assignee).to be_nil
      expect(private_notes.join("\n")).to include('no pudo entregar su respuesta', 'Fuera de la ventana de 24 horas')
    end

    it 'does not write to the customer again' do
      expect(WebMock).to have_requested(:post, %r{graph\.facebook\.com/.*/messages}).once
      expect(public_replies.count).to eq(1)
    end

    it 'hands off once even when Meta repeats the failed status or reports it late' do
      reply = public_replies.last
      Messages::StatusUpdateService.new(reply, 'failed', '131047: Re-engagement message').perform
      Messages::StatusUpdateService.new(reply, 'read').perform
      Messages::StatusUpdateService.new(reply, 'failed', '131047: Re-engagement message').perform
      run_queued_jobs

      expect(private_notes.grep(/no pudo entregar/).size).to eq(1)
    end

    it 'does not hand off again when a person gives the chat back to Captain and Meta repeats the failure' do
      reply = public_replies.last
      gx_conversation.update!(status: :pending, ai_assignee: gx_assistant)
      Messages::StatusUpdateService.new(reply, 'read').perform
      Messages::StatusUpdateService.new(reply, 'failed', '131047: Re-engagement message').perform
      run_queued_jobs

      expect(gx_conversation.reload).to be_pending
    end
  end

  context 'when the channel reports the failure later through the status webhook' do
    before do
      customer_writes('Hola')
      run_queued_jobs
    end

    it 'passes the chat to the team' do
      reply = public_replies.last
      Messages::StatusUpdateService.new(reply, 'failed', '(#131047) Re-engagement message').perform
      run_queued_jobs

      expect(gx_conversation.reload).to be_open
      expect(private_notes.join("\n")).to include('Fuera de la ventana de 24 horas')
    end
  end

  context 'when the failed answer does not count' do
    before do
      customer_writes('Hola')
      run_queued_jobs
    end

    it 'ignores an old failure when a later answer was delivered' do
      old = public_replies.last
      captain_message('Otra respuesta', status: :delivered)
      old.update!(status: :failed, external_error: '131047: Re-engagement message')
      run_queued_jobs

      expect(gx_conversation.reload).to be_pending
    end

    it 'counts the last bubble of an answer split in several messages' do
      captain_message('Segunda burbuja', status: :sent).update!(status: :failed, external_error: '131047: x')
      run_queued_jobs

      expect(gx_conversation.reload).to be_open
    end

    it 'ignores the failure of the first bubble when the second was delivered' do
      first = captain_message('Primera burbuja', status: :sent)
      captain_message('Segunda burbuja', status: :sent)
      first.update!(status: :failed, external_error: '131047: x')
      run_queued_jobs

      expect(gx_conversation.reload).to be_pending
    end

    it 'ignores a follow-up nudge' do
      nudge = captain_message('¿Sigues ahí?', status: :sent, content_attributes: { 'captain_followup' => Captain::Followup::Nudger::NUDGE_MARK })
      nudge.update!(status: :failed, external_error: '131047: x')
      run_queued_jobs

      expect(gx_conversation.reload).to be_pending
    end

    it 'ignores a template' do
      template = captain_message('Plantilla', status: :sent, additional_attributes: { 'template_params' => { 'name' => 'x' } })
      template.update!(status: :failed, external_error: '131047: x')
      run_queued_jobs

      expect(gx_conversation.reload).to be_pending
    end

    it 'ignores a failure once a person has the chat' do
      agent = create(:user, account: gx_account)
      reply = public_replies.last
      gx_conversation.update!(status: :open, assignee: agent, ai_assignee: nil)
      reply.update!(status: :failed, external_error: '131047: x')
      run_queued_jobs

      expect(private_notes).to be_empty
      expect(gx_conversation.reload.assignee).to eq(agent)
    end

    it 'ignores a failure after the customer wrote again' do
      reply = public_replies.last
      customer_writes('¿Hola?')
      reply.update!(status: :failed, external_error: '131047: x')
      perform_enqueued_jobs(only: described_class)

      expect(private_notes).to be_empty
    end
  end
end

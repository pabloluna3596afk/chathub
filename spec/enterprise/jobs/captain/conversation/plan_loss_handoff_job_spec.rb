require 'rails_helper'

RSpec.describe Captain::Conversation::PlanLossHandoffJob do
  before do
    captain_whatsapp_setup
    use_fake_model { |_history, _call| 'Hola, ¿en qué te ayudo?' }
    customer_writes('Hola')
    run_queued_jobs
    meta_sends.clear
  end

  def notes
    gx_conversation.messages.reload.where(private: true).pluck(:content).join("\n")
  end

  it 'passes a chat to the team with a note when the next customer message arrives without the feature' do
    gx_account.disable_features!(:captain_integration)
    travel(5.minutes)
    customer_writes('¿Siguen ahí?')
    run_queued_jobs

    expect(gx_conversation.reload).to be_open
    expect(notes).to include('ya no tiene disponible el agente de IA')
    expect(meta_sends).to be_empty
  end

  it 'passes every chat Captain was answering to the team when the account loses the feature, without writing to customers' do
    first = gx_conversation
    other = create(:conversation, account: gx_account, inbox: gx_inbox, status: :pending, ai_assignee: gx_assistant)
    taken = create(:conversation, account: gx_account, inbox: gx_inbox, status: :open, assignee: create(:user, account: gx_account))
    gx_account.disable_features!(:captain_integration)
    run_queued_jobs

    expect(first.reload).to be_open
    expect(other.reload).to be_open
    expect(other.messages.where(private: true).pluck(:content).join).to include('ya no tiene disponible')
    expect(taken.reload.messages.where(private: true)).to be_empty
    expect(meta_sends).to be_empty
  end

  it 'does nothing when the feature was switched back on before the job ran' do
    gx_account.disable_features!(:captain_integration)
    gx_account.enable_features!(:captain_integration)
    described_class.perform_now(gx_account.id)

    expect(gx_conversation.reload).to be_pending
  end

  it 'does not run when other features change' do
    expect { gx_account.disable_features!(:captain_integration_v2) }.not_to have_enqueued_job(described_class)
  end
end

require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# Reply cap per chat, monthly allowance and a lost job, from the customer's WhatsApp.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'limits from the WhatsApp webhook' do
  def talk(times)
    times.times do |index|
      travel(5.minutes)
      customer_writes("mensaje #{index + 1}")
      run_queued_jobs
    end
  end

  describe 'replies per chat' do
    it 'with a cap of 1 answers once and then says goodbye with the handoff message and hands over' do
      captain_whatsapp_setup(assistant_config: { 'max_replies_per_conversation' => 1 })
      use_fake_model { |_history, call| "Respuesta #{call}" }
      talk(2)

      expect(meta_sends.pluck(:text)).to eq(['Respuesta 1', I18n.t('conversations.captain.handoff', locale: 'es')])
      expect(gx_conversation).to be_open
      expect(gx_model.calls.size).to eq(1)
    end

    it 'with the factory cap of 20 still answers the 20th message and hands over on the 21st' do
      captain_whatsapp_setup
      use_fake_model { |_history, call| "Respuesta #{call}" }
      talk(20)
      expect(public_replies.count).to eq(20)
      expect(gx_conversation).to be_pending

      talk(1)
      expect(gx_model.calls.size).to eq(20)
      expect(gx_conversation).to be_open
    end

    it 'with no cap (0) keeps answering past 20 messages' do
      captain_whatsapp_setup(assistant_config: { 'max_replies_per_conversation' => 0 })
      use_fake_model { |_history, call| "Respuesta #{call}" }
      talk(22)

      expect(gx_model.calls.size).to eq(22)
      expect(gx_conversation).to be_pending
    end
  end

  describe 'monthly allowance' do
    before { captain_whatsapp_setup(plan: false) }

    it 'with exactly one response left answers and consumes it; the next message goes to a person without calling the model' do
      put_account_on_plan(gx_account, monthly_messages: 1)
      use_fake_model { |_history, call| "Respuesta #{call}" }
      talk(2)

      expect(captain_responses_used(gx_account)).to eq(1)
      expect(gx_model.calls.size).to eq(1)
      expect(meta_sends.first[:text]).to eq('Respuesta 1')
      expect(gx_conversation).to be_open
    end

    it 'with zero left a new customer is not charged, the model is never called and the team gets a private note (documented design)' do
      put_account_on_plan(gx_account, monthly_messages: 1, used: 1)
      use_fake_model { |_history, call| "Respuesta #{call}" }
      talk(1)

      expect(gx_model.calls.size).to eq(0)
      expect(captain_responses_used(gx_account)).to eq(1)
      expect(gx_conversation).to be_open
      expect(gx_conversation.messages.where(private: true).pluck(:content))
        .to eq([I18n.t('captain.notes.unavailable.quota_exhausted', assistant: gx_assistant.name, locale: 'es')])
    end

    it 'with one response left and two customers writing at once, exactly one is answered and charged' do
      put_account_on_plan(gx_account, monthly_messages: 1)
      use_fake_model { |_history, call| "Respuesta #{call}" }
      customer_writes('Hola desde el primero', from: '593990000001')
      customer_writes('Hola desde el segundo', from: '593990000002')
      run_queued_jobs

      expect(gx_model.calls.size).to eq(1)
      expect(captain_responses_used(gx_account)).to eq(1)
      expect(Conversation.where(inbox: gx_inbox).pluck(:status).sort).to eq(%w[open pending])
      expect(meta_sends.size).to eq(2)
    end
  end

  describe 'the job is lost before it runs (restart)' do
    before do
      captain_whatsapp_setup
      use_fake_model { |_history, call| "Respuesta #{call}" }
    end

    it 'the silence watchdog gets the customer answered once and charged once' do
      customer_writes('Hola')
      clear_enqueued_jobs
      travel(6.minutes)
      Captain::SilenceWatchdogJob.perform_now
      run_queued_jobs
      travel(10.minutes)
      Captain::SilenceWatchdogJob.perform_now
      run_queued_jobs

      expect(meta_sends.pluck(:text)).to eq(['Respuesta 1'])
      expect(captain_responses_used(gx_account)).to eq(1)
      expect(gx_conversation).to be_pending
    end
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# what the reports say matches what the customers lived: replies, handoffs, reasons and the allowance used.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'numbers that must match the chats' do
  let(:failure) do
    { 'response' => 'conversation_handoff', 'error' => true, 'error_transient' => false, 'error_reason' => 'openai_error',
      'handoff_tool_called' => false }
  end

  before do
    captain_whatsapp_setup
    use_fake_model do |history, _call|
      text = history.last[:content].to_s
      if text.include?('persona')
        model_hands_off('')
      elsif text.include?('falla')
        failure
      else
        'Claro, te cuento.'
      end
    end
    {
      '593990000001' => 'Quiero saber el precio',
      '593990000002' => 'Quiero hablar con una persona',
      '593990000003' => 'falla el sistema'
    }.each do |phone, text|
      customer_writes(text, from: phone)
      run_queued_jobs
    end
  end

  def conversations = Conversation.where(inbox: gx_inbox).order(:id)

  it 'the handoffs counted are the chats that went to the team, with their category' do
    outcomes = ConversationOutcome.where(account: gx_account)
    handed = outcomes.where.not(handoff_at: nil)

    expect(handed.count).to eq(conversations.count(&:open?))
    expect(handed.pluck(:conversation_id)).to match_array(conversations.select(&:open?).map(&:id))
    expect(handed.pluck(:handoff_reason_category)).to all(be_present)
  end

  it 'the allowance used is the number of answers the customers received from the model' do
    answers_from_model = 1 # only the first customer got a model answer; the other two are handoff messages
    expect(gx_account.reload.current_usage_period.responses_consumed).to eq(answers_from_model)
  end

  it 'each decision names the reason that really happened in its chat' do
    reasons = conversations.map { |conversation| conversation.captain_decisions.pluck(:reason_code) }

    expect(reasons).to eq([['model_reply'], ['tool_handoff'], ['error_handoff']])
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

require 'rails_helper'

RSpec.describe Captain::Tools::BasePublicTool do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, status: :pending, ai_assignee: assistant) }
  let(:message) { create(:message, conversation: conversation, account: account, message_type: :incoming) }
  let(:context) do
    Struct.new(:state).new({ conversation: { id: conversation.id }, responding_to_message_id: message.id,
                             captain_turn: Captain::Conversation::TurnAuthority.capture(conversation, assistant, message.id) })
  end

  before do
    account.enable_features!(:captain_integration, :captain_integration_v2)
    create(:captain_inbox, inbox: inbox, captain_assistant: assistant)
  end

  after { Captain::Assistant::TransientErrors.reset!(conversation.id) }

  # Another connection, as the WhatsApp worker has, with a limit like the one that made the message fail.
  def save_customer_message
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        connection.execute("SET statement_timeout = '3s'")
        row = Conversation.find(conversation.id)
        row.messages.create!(account_id: row.account_id, inbox_id: row.inbox_id, message_type: :incoming, sender: row.contact, content: 'Hola?')
        :saved
      rescue ActiveRecord::StatementInvalid => e
        e.class.name
      ensure
        connection.execute('RESET statement_timeout')
      end
    end.value
  end

  %w[GET POST].each do |http_method|
    it "saves a customer message that arrives while a #{http_method} tool waits for its service" do
      tool = Captain::Tools::HttpTool.new(assistant, build(:captain_custom_tool, account: account, http_method: http_method))
      turn = context
      saved = nil
      allow(tool).to receive(:perform) do
        saved = save_customer_message
        'order found'
      end

      result = tool.execute(turn)

      expect(saved).to eq(:saved)
      expect(result).to eq('order found')
      expect(conversation.messages.incoming.pluck(:content)).to include('Hola?')
    end
  end

  it 'drops what a lookup found when a person took the conversation meanwhile' do
    tool = Captain::Tools::HttpTool.new(assistant, build(:captain_custom_tool, account: account, http_method: 'GET'))
    turn = context
    allow(tool).to receive(:perform) do
      Conversation.find(conversation.id).update!(status: :open, assignee: create(:user, account: account))
      'private data'
    end

    expect(tool.execute(turn)).to eq(described_class::AUTHORITY_LOST)
  end

  it 'marks which tools wait for a service and which change the conversation under its lock' do
    external = %w[HttpTool McpTool FaqLookupTool ShopifyProductSearchTool BookAppointmentTool CheckAvailabilityTool AppointmentListTool
                  CancelAppointmentTool RescheduleAppointmentTool ConfirmAppointmentTool ProposeAppointmentTool]
    local = %w[HandoffTool ResolveConversationTool AddPrivateNoteTool UpdatePriorityTool SendTemplateTool]
    unlocked = (external + local).select { |name| "Captain::Tools::#{name}".constantize.allocate.calls_external_service? }

    expect(unlocked).to eq(external)
  end
end

# A Captain customer as the product sees it: a connected WhatsApp inbox with an active assistant, a customer writing
# through the WhatsApp webhook, the queued job run, and what finally goes out to Meta. Only the AI model is simulated.
module CaptainGuaranteesHelpers
  # Stands in for Captain::Assistant::AgentRunnerService: the "model" is a block that sees the history and answers.
  class FakeModel
    attr_reader :calls

    def initialize(&script)
      @script = script
      @calls = []
    end

    def new(**options)
      Runner.new(self, options)
    end

    def record(history)
      @calls << history
      @script.call(history, @calls.size)
    end

    class Runner # rubocop:disable Style/OneClassPerFile
      def initialize(model, options)
        @model = model
        @options = options
        @handoff_done = false
      end

      def generate_response(message_history: [])
        answer = @model.record(message_history)
        answer = { 'response' => answer } if answer.is_a?(String)
        @handoff_done = true if answer['handoff_tool_called']
        text = answer['response'].to_s
        { 'response_parts' => [{ 'text' => text, 'citation_indexes' => [] }] }.merge(answer)
      end

      def last_run_result = nil
      def response_discarded? = false
      def handoff_completed? = @handoff_done
    end
  end

  def gx_account = @gx_account
  def gx_inbox = @gx_inbox
  def gx_assistant = @gx_assistant
  def gx_model = @gx_model

  CUSTOMER_PHONE = '593991230000'.freeze

  def captain_whatsapp_setup(assistant_config: {}, locale: 'es', plan: true, channel_attributes: {})
    @gx_account = create(:account, locale: locale)
    put_account_on_plan(@gx_account, monthly_messages: 100) if plan
    @gx_account.enable_features!(:captain_integration, :captain_integration_v2)
    channel_options = { provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false }.merge(channel_attributes)
    channel = create(:channel_whatsapp, account: @gx_account, **channel_options)
    @gx_inbox = channel.inbox
    @gx_assistant = create(:captain_assistant, account: @gx_account, config: assistant_config)
    create(:captain_inbox, captain_assistant: @gx_assistant, inbox: @gx_inbox)
    stub_meta_send
    stub_request(:get, /gravatar\.com/).to_return(status: 404, body: '')
    [@gx_account, @gx_inbox, @gx_assistant]
  end

  # Everything the business sent to the customer through Meta, in order: [{ type:, text:, raw: }].
  def meta_sends
    @meta_sends ||= []
  end

  def stub_meta_send
    @meta_sends = []
    stub_request(:post, %r{graph\.facebook\.com/.*/messages}).to_return do |request|
      body = JSON.parse(request.body)
      @meta_sends << { type: body['type'], text: body.dig('text', 'body') || body.dig('interactive', 'body', 'text'), raw: body }
      { status: 200, body: { messages: [{ id: "wamid.out#{@meta_sends.size}" }] }.to_json, headers: { 'Content-Type' => 'application/json' } }
    end
  end

  def whatsapp_incoming(message, from: CUSTOMER_PHONE, name: 'Camila', id: nil)
    base = { id: id || "wamid.#{SecureRandom.uuid}", from: from, timestamp: Time.current.to_i.to_s }
    params = { object: 'whatsapp_business_account',
               entry: [{ changes: [{ value: { contacts: [{ wa_id: from, profile: { name: name } }],
                                              messages: [base.merge(message)] } }] }] }.with_indifferent_access
    Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: @gx_inbox, params: params).perform
    params
  end

  def customer_writes(text, **)
    whatsapp_incoming({ type: 'text', text: { body: text } }, **)
  end

  def gx_conversation
    Conversation.where(inbox: @gx_inbox).order(:id).last
  end

  # What the model does when it decides to bring in a person: the real handoff tool (what the customer still needs to hear
  # goes in its customer_reply) and then its own final words, which the system does not send.
  def model_hands_off(customer_reply = nil, reason_category: 'customer_request', final_text: '', basis: 'customer_asked_or_accepted')
    context = Struct.new(:state).new({ conversation: { id: gx_conversation.id },
                                       responding_to_message_id: gx_conversation.messages.incoming.maximum(:id) })
    Captain::Tools::HandoffTool.new(@gx_assistant).perform(context, reason_category: reason_category, customer_reply: customer_reply,
                                                                    basis: basis)
    { 'response' => final_text, 'handoff_tool_called' => true }
  end

  def use_fake_model(&)
    @gx_model = FakeModel.new(&)
    allow(Captain::Assistant::AgentRunnerService).to receive(:new) { |**options| @gx_model.new(**options) }
    @gx_model
  end

  # Runs every queued job, including the ones they queue, the way a worker would once the waits are over.
  def run_queued_jobs(limit: 10)
    limit.times do
      break if enqueued_jobs.empty?

      perform_enqueued_jobs
    end
  end

  def public_replies(conversation = gx_conversation)
    conversation.messages.reload.where(private: false, message_type: :outgoing).order(:id)
  end
end

RSpec.configure { |config| config.include CaptainGuaranteesHelpers }

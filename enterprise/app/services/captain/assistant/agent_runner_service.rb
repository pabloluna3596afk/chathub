require 'agents'
require 'agents/instrumentation'

class Captain::Assistant::AgentRunnerService # rubocop:disable Metrics/ClassLength
  include Captain::Assistant::RunnerCallbacksHelper
  include Captain::Assistant::RunnerHandoffHelper
  include Captain::Assistant::AgentRunResponse
  include Captain::Assistant::RunnerInstrumentationHelper
  include Captain::Assistant::TracePayloadHelper
  include Captain::Assistant::RunnerStateHelper
  include Captain::Assistant::PromiseHandoff

  class LeakedToolCallError < StandardError; end
  # What a photo that cannot be downloaded or read raises before the model is called.
  UNREADABLE_IMAGE_ERRORS = [Faraday::ConnectionFailed, SystemCallError, IOError].freeze

  attr_reader :last_run_result

  REPLY_SUGGESTION_SOURCE = 'copilot_reply_suggestion'.freeze
  ONBOARDING_PLAYGROUND_SOURCE = 'onboarding_playground'.freeze
  RunOptions = Data.define(:callbacks, :source, :responding_to_message_id, :runtime_configuration, :captain_turn) do
    def initialize(callbacks: {}, source: nil, responding_to_message_id: nil, runtime_configuration: nil, captain_turn: nil)
      super
    end
  end

  # Keep request-scoped behavior in RunOptions so the runner's core dependencies stay stable.
  def initialize(assistant:, conversation: nil, run_options: RunOptions.new)
    @assistant = assistant
    @conversation = conversation
    @callbacks = run_options.callbacks
    @source = run_options.source
    @responding_to_message_id = run_options.responding_to_message_id
    @runtime_configuration = run_options.runtime_configuration
    @captain_turn = run_options.captain_turn
    if @captain_turn.nil? && @conversation && @source.blank?
      @captain_turn = Captain::Conversation::TurnAuthority.capture(::Conversation.find(@conversation.id), @assistant, @responding_to_message_id)
    end

    @handoff_tool_called = false
    @handoff_tool_completed = false
  end

  def generate_response(message_history: [])
    Captain::Assistant::TransientErrors.reset!(@conversation&.id)
    run_agents_with_leak_retry(message_history)

    record_turn_start(@last_run_result)
    @last_run_result = rewrite_oversized_response(@last_run_result) if response_too_long?(@last_run_result)

    raise "Captain response exceeds the channel limit of #{message_length_limit} characters" if response_too_long?(@last_run_result)
    raise LeakedToolCallError, 'Captain replied with tool call text' if leaked_tool_call?

    process_agent_result(@last_run_result).tap { |response| hand_off_for_promise(response, message_history) }
  rescue StandardError => e
    # In rake/local runs, conversation may not be present, so account is optional here.
    ChatwootExceptionTracker.new(e, account: @conversation&.account).capture_exception
    Rails.logger.error "[Captain V2] AgentRunnerService error: #{e.class}"
    Rails.logger.error e.backtrace.join("\n")

    error_response(e)
  end

  def response_discarded? = @response_discarded == true

  def handoff_completed? = @handoff_tool_completed == true

  private

  def run_agents_with_leak_retry(message_history)
    run_agents(message_history)
    # Replaying a turn must not repeat a tool's side effects or revive a discarded reply.
    run_agents(message_history) if leaked_tool_call? && !@tool_executed && !response_discarded?
    raise LeakedToolCallError, 'Captain replied with tool call text' if leaked_tool_call?
  end

  def run_agents(message_history)
    run_once(message_history)
  rescue *UNREADABLE_IMAGE_ERRORS
    # A photo that cannot be read must not cost the customer the answer to the text that came with it.
    raise if @tool_executed || !images_in?(message_history)

    run_once(without_images(message_history))
  end

  def run_once(message_history)
    message_to_process, context = run_payload(message_history)
    @last_run_result = runner.run(message_to_process, context: context, max_turns: 10)
    raise @last_run_result.error if @last_run_result.error
  end

  def image_part?(part) = part.is_a?(Hash) && part[:type].to_s == 'image_url'

  def images_in?(message_history)
    message_history.any? { |msg| msg[:content].is_a?(Array) && msg[:content].any? { |part| image_part?(part) } }
  end

  def without_images(message_history)
    message_history.map do |msg|
      next msg unless msg[:content].is_a?(Array)

      parts = msg[:content].map { |part| image_part?(part) ? { type: 'text', text: '[The image could not be opened.]' } : part }
      msg.merge(content: parts)
    end
  end

  def leaked_tool_call?
    Captain::Assistant::ResponseParts.from_response(@last_run_result.output).leaked_tool_call?
  end

  def build_context(message_history)
    conversation_history = message_history.map do |msg|
      content = msg[:content]
      # Preserve multimodal arrays (with image_url entries) as-is for the runner to restore with attachments.
      # Only extract text from non-array formats (hashes from agent structured output, plain strings).
      content = extract_text_from_content(content) unless content.is_a?(Array)

      {
        role: msg[:role].to_sym,
        content: content,
        agent_name: msg[:agent_name]
      }
    end

    {
      session_id: "#{@assistant.account_id}_#{@conversation&.display_id}",
      conversation_history: conversation_history,
      state: build_state
    }
  end

  def extract_last_user_message(message_history)
    last_user_msg = message_history.reverse.find { |msg| msg[:role] == 'user' }
    return '' if last_user_msg.blank?

    content = last_user_msg[:content]
    return extract_text_from_content(content) unless content.is_a?(Array)

    content
  end

  def message_history_without_last_user_message(message_history)
    last_user_index = message_history.rindex { |msg| msg[:role] == 'user' }
    return message_history if last_user_index.nil?

    message_history.reject.with_index { |_msg, index| index == last_user_index }
  end

  def extract_text_from_content(content)
    # Handle structured output from agents
    if content.is_a?(Hash)
      response_text = Captain::Assistant::ResponseParts.from_response(content).plain_text
      return response_text.presence || content.to_s
    end

    return content unless content.is_a?(Array)

    text_parts = content.select { |part| part[:type] == 'text' }.pluck(:text)
    text_parts.join(' ')
  end

  def build_and_wire_agents
    return [reply_suggestion_agent] if reply_suggestion?

    # The initial test chat must not run account tools or live scenarios.
    if @source == ONBOARDING_PLAYGROUND_SOURCE
      agent = @assistant.agent
      return [agent.clone(tools: agent.tools.select { |tool| tool.is_a?(Captain::Tools::FaqLookupTool) })]
    end

    return default_agent_graph unless @runtime_configuration

    assistant_agent = configure_custom_tools(@assistant.agent(runtime_configuration: @runtime_configuration))
    assistant_agent = with_messaging_tools(with_appointment_tools(assistant_agent))
    scenario_agents = @runtime_configuration.scenarios.map do |scenario|
      scenario_agent = scenario.agent(runtime_configuration: @runtime_configuration,
                                      runtime_agent_name: @runtime_configuration.agent_name_for(scenario))
      with_assistant_abilities(configure_custom_tools(scenario_agent))
    end

    wire_agents(assistant_agent, scenario_agents)
  end

  def default_agent_graph
    assistant_agent = with_messaging_tools(with_appointment_tools(configure_custom_tools(@assistant.agent)))
    scenario_agents = @assistant.scenarios.enabled.map { |scenario| with_assistant_abilities(configure_custom_tools(scenario.agent)) }

    wire_agents(assistant_agent, scenario_agents)
  end

  def configure_custom_tools(agent)
    return agent if agent.tools.empty? && !can_verify_email?

    tools = if @source.present?
              agent.tools.map(&:for_copilot)
            else
              agent.tools.map { |tool| tool.is_a?(Captain::Tools::HttpTool) ? tool.custom_tool.tool(@assistant) : tool }
            end
    agent.clone(tools: tools + email_verification_tools)
  end

  def email_verification_tools
    return [] unless can_verify_email?

    [Captain::Tools::SendEmailVerificationCodeTool.new(@assistant), Captain::Tools::VerifyEmailCodeTool.new(@assistant)]
  end

  def wire_agents(assistant_agent, scenario_agents)
    assistant_agent.register_handoffs(*scenario_agents) if scenario_agents.any?
    scenario_agents.each { |scenario_agent| scenario_agent.register_handoffs(assistant_agent) }

    [assistant_agent] + scenario_agents
  end

  # A scenario is the same business talking: besides its own tools it keeps the FAQ lookup and the appointment and
  # messaging tools of the assistant, under the same conditions. A tool the scenario already has is not added twice.
  def with_assistant_abilities(agent)
    faq = [@assistant.class.resolve_tool_class('faq_lookup').new(@assistant)]
    agent = agent.clone(tools: unique_tools(agent.tools + faq))
    agent = with_appointment_tools(agent)
    with_messaging_tools(agent)
  end

  def unique_tools(tools)
    tools.uniq(&:name)
  end

  # The appointment tools exist only in a conversation whose inbox has appointments active.
  def with_appointment_tools(agent)
    return agent unless @conversation && @assistant.appointments_active_in?(@conversation.inbox)

    agent.clone(tools: unique_tools(agent.tools + @assistant.appointment_tools))
  end

  # The Flow and template tools exist only in a real conversation of an inbox where the owner allowed them.
  def with_messaging_tools(agent)
    return agent unless @conversation && @responding_to_message_id && @assistant.messaging_active_in?(@conversation.inbox)

    agent.clone(tools: unique_tools(agent.tools + @assistant.messaging_tools))
  end

  def reply_suggestion_agent
    agent = @assistant.agent
    agent.clone(
      instructions: ->(context) { @assistant.agent_instructions(context, prompt_template: 'copilot_reply_suggestion') },
      tools: agent.tools.select(&:read_only?).map(&:for_copilot)
    )
  end

  def reply_suggestion? = @source == REPLY_SUGGESTION_SOURCE

  def runner
    @runner ||= begin
      Llm::Config.refresh!
      agents = build_and_wire_agents
      configured_runner = Agents::Runner.with_agents(*agents)
      configured_runner = configure_runner_handoffs(configured_runner, agents.first)
      configured_runner = add_usage_metadata_callback(configured_runner)
      configured_runner = add_callbacks_to_runner(configured_runner) if @callbacks.any?
      install_instrumentation(configured_runner)
      configured_runner
    end
  end

  def run_payload(message_history)
    message_to_process = extract_last_user_message(message_history)
    context = build_context(message_history_without_last_user_message(message_history))
    enrich_context_with_trace_payload!(context, message_history, message_to_process)
    [message_to_process, context]
  end
end

require 'agents'

class Captain::Tools::BasePublicTool < Agents::Tool
  NEWER_MESSAGE_ARRIVED = 'Tool skipped because a newer customer message arrived'.freeze
  AUTHORITY_LOST = 'Tool skipped because Captain no longer owns this conversation turn'.freeze
  # The most characters of a tool result the model sees; the 1 MB download limit of the HTTP tool stays as it is.
  MAX_RESULT_CHARACTERS = 20_000
  RESULT_CUT_NOTICE = '[The result was cut because it is too long. What you see is incomplete: do not present it as the whole answer.]'.freeze

  def self.model_fills_verified_values? = false

  def initialize(assistant)
    @assistant = assistant
    super()
  end

  def read_only? = false

  # A tool that waits for another service runs without the conversation lock: while it is held, a new customer message
  # cannot be saved. The other tools keep it, so their change and the ownership check are one step.
  def calls_external_service? = false

  def for_copilot = self

  def limit_result(text)
    return text unless text.is_a?(String) && text.length > MAX_RESULT_CHARACTERS

    "#{text[0, MAX_RESULT_CHARACTERS]}\n\n#{RESULT_CUT_NOTICE}"
  end

  def self.register_generated(namespace, class_name, tool_class)
    namespace.send(:remove_const, class_name) if namespace.const_defined?(class_name, false)
    namespace.const_set(class_name, tool_class)
  end

  def execute(tool_context, **params)
    return execute_authorized(tool_context, **params) if tool_context.state[:source].present?

    conversation = find_conversation(tool_context.state)
    return failure_result(AUTHORITY_LOST, tool_context.state) unless conversation
    return execute_unlocked(conversation, tool_context, **params) if calls_external_service?

    with_turn(conversation, tool_context) { execute_authorized(tool_context, **params) }
  end

  def execute_authorized(tool_context, **params)
    refusal = refuse_execution(tool_context)
    refusal || perform(tool_context, **params)
  end

  def active?
    # Public tools are always active
    true
  end

  def permissions
    # Override in subclasses to specify required permissions
    # Returns empty array for public tools (no permissions required)
    []
  end

  private

  # Checks the turn under a short lock, calls the service without it and checks again: what a tool found is of no use
  # once the conversation belongs to someone else. A tool that changed something always reports what it did.
  def execute_unlocked(conversation, tool_context, **params)
    refusal = with_turn(conversation, tool_context) { refuse_execution(tool_context) }
    return refusal if refusal

    result = perform(tool_context, **params)
    return result unless read_only?

    with_turn(conversation, tool_context) { result }
  end

  def with_turn(conversation, tool_context)
    conversation.with_lock do
      next yield if Captain::Conversation::TurnAuthority.authorized?(conversation, @assistant, tool_context.state[:captain_turn])

      failure_result(AUTHORITY_LOST, tool_context.state)
    end
  end

  def refuse_execution(tool_context)
    return if read_only?

    Captain::Assistant::TransientErrors.mark_side_effect!(tool_context.state.dig(:conversation, :id))
    state = tool_context.state
    return failure_result(NEWER_MESSAGE_ARRIVED, state) if captain_v2_enabled? && newer_customer_message_arrived?(state)

    Captain::Assistant::TransientErrors.mark_message_side_effect!(state[:responding_to_message_id])
    nil
  end

  def account_scoped(model_class)
    model_class.where(account_id: @assistant.account_id)
  end

  def failure_result(message, state)
    state&.dig(:source) == 'playground' ? "ERROR: #{message}" : message
  end

  def find_conversation(state)
    conversation_id = state&.dig(:conversation, :id)
    return nil unless conversation_id

    account_scoped(::Conversation).find_by(id: conversation_id)
  end

  def find_contact(state)
    contact_id = state&.dig(:contact, :id)
    return nil unless contact_id

    account_scoped(::Contact).find_by(id: contact_id)
  end

  def captain_v2_enabled?
    @assistant.account.feature_enabled?('captain_integration_v2')
  end

  def newer_customer_message_arrived?(state)
    responding_to_message_id = state&.dig(:responding_to_message_id)
    return false if responding_to_message_id.blank?

    conversation_id = state&.dig(:conversation, :id)

    ::Message.uncached do
      account_scoped(::Message)
        .where(conversation_id: conversation_id)
        .captain_response_triggering
        .exists?(['messages.id > ?', responding_to_message_id])
    end
  end

  def log_tool_usage(action, details = {})
    Rails.logger.info do
      "#{self.class.name}: #{action} for assistant #{@assistant&.id} - #{details.inspect}"
    end
  end
end

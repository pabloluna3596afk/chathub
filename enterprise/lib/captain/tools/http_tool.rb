require 'agents'

class Captain::Tools::HttpTool < Captain::Tools::BasePublicTool
  UNAVAILABLE = 'This tool is unavailable right now. Do not call it again in this conversation.'.freeze

  class NoLongerAvailable < StandardError; end

  def initialize(assistant, custom_tool)
    @custom_tool = custom_tool
    super(assistant)
  end

  def active?
    @custom_tool.enabled?
  end

  def perform(tool_context, **params)
    arguments = arguments_for(tool_context, params)
    annotate(limit_result(execute_tool_request(tool_context, arguments)), tool_context, params)
  rescue Captain::ParamSources::Unavailable => e
    failure_result(e.message, tool_context.state)
  end

  attr_reader :custom_tool

  def read_only?
    @custom_tool.http_method == 'GET'
  end

  def calls_external_service? = true

  def for_copilot
    @custom_tool.tool(@assistant, base_class: Captain::Tools::CopilotHttpTool)
  end

  private

  def execute_tool_request(tool_context, params)
    drops = variable_drops(tool_context.state)
    url = @custom_tool.build_request_url(params, drops: drops)
    body = @custom_tool.build_request_body(params, drops: drops)

    response_body = execute_http_request(url, body, tool_context)
    @custom_tool.format_response(response_body, drops: drops)
  rescue NoLongerAvailable
    failure_result(UNAVAILABLE, tool_context.state)
  rescue Captain::Tools::HttpAction::PendingActionError => e
    failure_result(e.message, tool_context.state)
  rescue Variables::DeliveryRenderer::Error => e
    failure_result(I18n.t('variables.tool_render_failed', locale: @assistant.account.locale, path: e.path, status: e.status), tool_context.state)
  rescue StandardError => e
    Rails.logger.error("HttpTool execution error for #{@custom_tool.slug}: #{e.class}#{error_code(e)}")
    failure_result('An error occurred while executing the request', tool_context.state)
  end

  # The message of an error can carry text from the other service, so only the class and the status are logged.
  def error_code(error)
    code = error.message[/\A\d{3}\b/] if error.is_a?(SafeFetch::HttpError)
    code ? " (#{code})" : ''
  end

  def arguments_for(tool_context, params)
    return params unless @custom_tool.requires_verified_customer?

    verified_email = Captain::ParamSources.verified_email(find_conversation(tool_context.state))
    email_param = @custom_tool.verified_email_param
    email_param ? params.merge(email_param.to_sym => verified_email) : params
  end

  def annotate(result, _tool_context, _params)
    result
  end

  def variable_drops(state)
    conversation = find_conversation(state)
    contact = conversation ? conversation.contact : find_contact(state)
    Variables::ContextFactory.new(
      account: @assistant.account, records: { conversation: conversation, contact: contact, assistant: @assistant }
    ).build(surface: 'captain')
  end

  # Limit response size to prevent memory exhaustion and match LLM token limits
  # 1MB of text is about 250K tokens, exceeding most LLM context windows
  MAX_RESPONSE_SIZE = 1.megabyte

  # Route through SafeFetch so custom tool requests share the app's centralized HTTP
  # fetching (resolution, timeouts, response size limits, and redirect handling).
  def execute_http_request(url, body, tool_context)
    raise NoLongerAvailable unless still_available?

    return fetch_response(url, body, tool_context) if read_only?

    action = Captain::Tools::HttpAction.new(@assistant, @custom_tool, tool_context,
                                            conversation: find_conversation(tool_context.state), request: { url: url, body: body })
    action.perform { |action_id| fetch_response(url, body, tool_context, action_id: action_id) }
  end

  # The turn may have loaded this tool before an admin disabled, removed or moved it, so the record is read again right
  # before the request goes out.
  def still_available?
    Captain::CustomTool.exists?(id: @custom_tool.id, assistant_id: @custom_tool.assistant_id, enabled: true)
  end

  def fetch_response(url, body, tool_context, action_id: nil)
    json_body = body if @custom_tool.http_method == 'POST'
    auth_headers = @custom_tool.build_auth_headers
    headers = request_headers(tool_context, json_body, auth_headers)
    headers['Idempotency-Key'] = action_id if action_id

    response_body = +''
    SafeFetch.fetch(
      url,
      method: @custom_tool.http_method == 'POST' ? :post : :get,
      body: json_body,
      headers: headers,
      sensitive_headers: auth_headers.keys + %w[X-Chatwoot-Contact-Email X-Chatwoot-Contact-Phone],
      http_basic_authentication: @custom_tool.build_basic_auth_credentials,
      max_bytes: MAX_RESPONSE_SIZE,
      validate_content_type: false
    ) { |result| response_body = result.tempfile.read }
    response_body
  end

  def request_headers(tool_context, json_body, auth_headers)
    headers = auth_headers.dup
    headers.merge!(@custom_tool.build_metadata_headers(tool_context&.state || {}))
    headers['Content-Type'] = 'application/json' if json_body.present?
    headers
  end
end

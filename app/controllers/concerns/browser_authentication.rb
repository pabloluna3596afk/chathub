module BrowserAuthentication
  BROWSER_AUTH_HEADERS = %w[uid client access-token].freeze

  private

  def browser_credentials
    value = cookies['cw_d_session_info']
    return if value.blank?

    credentials = JSON.parse(value)
    return false unless credentials.is_a?(Hash) && credentials.values_at(*BROWSER_AUTH_HEADERS).all?(String)

    credentials.slice(*BROWSER_AUTH_HEADERS)
  rescue JSON::ParserError
    false
  end
end

module OauthBrowserState
  BROWSER_AUTH_HEADERS = %w[uid client access-token].freeze

  private

  def remember_oauth_state(provider, state)
    return state if state.blank?

    context = { account_id: Current.account.id, user_id: Current.user.id, browser_authenticated: cookies['cw_d_session_info'].present? }
    Oauth::StateStore.write(provider, state, context)
    cookies.signed[oauth_state_cookie_name(provider)] = {
      value: state, httponly: true, secure: request.ssl?, same_site: :lax, expires: Oauth::StateStore::TTL.from_now
    }
    state
  end

  def oauth_state_from_browser?(provider, account_id:)
    browser_state = cookies.signed[oauth_state_cookie_name(provider)]
    return false unless [browser_state, params[:state]].all?(String)
    return false unless ActiveSupport::SecurityUtils.secure_compare(browser_state, params[:state])

    cookies.delete(oauth_state_cookie_name(provider))
    context = Oauth::StateStore.consume(provider, params[:state])
    return false unless context && context['account_id'] == account_id

    return false unless oauth_initiator_matches?(context)

    AccountUser.joins(:account).exists?(account_id: account_id, user_id: context['user_id'], role: :administrator, accounts: { status: :active })
  end

  def oauth_initiator_matches?(context)
    credentials = oauth_browser_credentials
    return false if credentials == false
    return false if context['browser_authenticated'] && credentials.nil?

    credentials.to_h.each { |key, value| request.headers[key] ||= value }
    user = set_user_by_token(:user)
    return user.id == context['user_id'] if user

    credentials.nil?
  end

  def oauth_browser_credentials
    value = cookies['cw_d_session_info']
    return if value.blank?

    credentials = JSON.parse(value)
    return false unless credentials.is_a?(Hash) && credentials.values_at(*BROWSER_AUTH_HEADERS).all?(String)

    credentials.slice(*BROWSER_AUTH_HEADERS)
  rescue JSON::ParserError
    false
  end

  def oauth_state_cookie_name(provider)
    "#{provider}_oauth_state"
  end
end

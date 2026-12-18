module OauthBrowserState
  private

  def remember_oauth_state(provider, state)
    return state if state.blank?

    Oauth::StateStore.write(provider, state, account_id: Current.account.id, user_id: Current.user.id)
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

    authenticated_user = set_user_by_token(:user)
    return false if authenticated_user && authenticated_user.id != context['user_id']

    AccountUser.joins(:account).exists?(account_id: account_id, user_id: context['user_id'], role: :administrator, accounts: { status: :active })
  end

  def oauth_state_cookie_name(provider)
    "#{provider}_oauth_state"
  end
end

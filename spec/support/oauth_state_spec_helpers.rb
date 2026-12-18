module OauthStateSpecHelpers
  def set_oauth_state_cookie(provider, state, account:, user:, url: nil)
    name = "#{provider}_oauth_state"
    jar = ActionDispatch::TestRequest.create.cookie_jar
    jar.signed[name] = state
    cookies.merge("#{name}=#{Rack::Utils.escape(jar[name])}; path=/", url && URI(url))
    context = { account_id: account.id, user_id: user.id, browser_authenticated: cookies['cw_d_session_info'].present? }
    Oauth::StateStore.write(provider, state, context)
  end
end

RSpec.configure do |config|
  config.include OauthStateSpecHelpers, type: :request
end

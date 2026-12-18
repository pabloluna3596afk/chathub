module OauthStateSpecHelpers
  def set_oauth_state_cookie(provider, state, account:, user:, url: nil)
    name = "#{provider}_oauth_state"
    jar = ActionDispatch::TestRequest.create.cookie_jar
    jar.signed[name] = state
    cookies.merge("#{name}=#{Rack::Utils.escape(jar[name])}; path=/", url && URI(url))
    Oauth::StateStore.write(provider, state, account_id: account.id, user_id: user.id)
  end
end

RSpec.configure do |config|
  config.include OauthStateSpecHelpers, type: :request
end

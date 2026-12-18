# OmniAuth configuration
# Sets the full host URL for callbacks and proper redirect handling
OmniAuth.config.full_host = ENV.fetch('FRONTEND_URL', 'http://localhost:3000')

Rails.application.config.middleware.use OmniAuth::Builder do
  provider :google_oauth2, ENV.fetch('GOOGLE_OAUTH_CLIENT_ID', nil), ENV.fetch('GOOGLE_OAUTH_CLIENT_SECRET', nil), {
    access_type: 'online',
    overridable_authorize_options: []
  }
end

OmniAuth.config.before_request_phase = lambda do |env|
  next unless env['omniauth.strategy'].name == 'google_oauth2'

  env['rack.session']['omniauth.params'] = Rack::Request.new(env).params.slice('redirect_url', 'sso_account_id', 'sso_conversation_id')
end

OmniAuth.config.after_request_phase = lambda do |env|
  next unless env['omniauth.strategy'].name == 'google_oauth2'

  state = env['rack.session']['omniauth.state']
  Oauth::StateStore.write('google_sign_in', state, true) if state.present?
end

OmniAuth.config.before_callback_phase = lambda do |env|
  next unless env['omniauth.strategy'].name == 'google_oauth2'

  state = Rack::Request.new(env).params['state']
  env['rack.session'].delete('omniauth.state') unless Oauth::StateStore.consume('google_sign_in', state)
end

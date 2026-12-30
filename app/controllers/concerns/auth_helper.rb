module AuthHelper
  def send_auth_headers(user)
    data = user.create_new_auth_token
    response.headers[DeviseTokenAuth.headers_names[:'access-token']] = data['access-token']
    response.headers[DeviseTokenAuth.headers_names[:'token-type']]   = 'Bearer'
    response.headers[DeviseTokenAuth.headers_names[:client]]       = data['client']
    response.headers[DeviseTokenAuth.headers_names[:expiry]]       = data['expiry']
    response.headers[DeviseTokenAuth.headers_names[:uid]]          = data['uid']
    track_auth_session(user, data['client'])
  end

  private

  def track_auth_session(user, client_id)
    UserSessionTrackingService.new(user: user, request: request, client_id: client_id).create_or_update!
  rescue StandardError => e
    Rails.logger.warn "Session tracking failed: #{e.message}"
  end
end

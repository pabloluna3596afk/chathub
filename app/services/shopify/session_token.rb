class Shopify::SessionToken
  class Invalid < StandardError; end

  def self.verify!(token)
    secret = GlobalConfigService.load('SHOPIFY_CLIENT_SECRET', nil)
    client_id = GlobalConfigService.load('SHOPIFY_CLIENT_ID', nil)
    raise Invalid, 'Shopify authentication is unavailable' if secret.blank? || client_id.blank?

    payload = JWT.decode(token, secret, true, algorithm: 'HS256', verify_expiration: true,
                                              verify_not_before: true, verify_aud: true, aud: client_id,
                                              required_claims: %w[exp nbf aud iss dest sub]).first
    destination = URI.parse(payload.fetch('dest'))
    shop = destination.host
    unless Shopify::ShopDomain.valid?(shop) && payload['dest'] == "https://#{shop}" && payload['iss'] == "https://#{shop}/admin"
      raise Invalid, 'Invalid Shopify token destination'
    end

    shop
  rescue JWT::DecodeError, URI::InvalidURIError, KeyError, TypeError
    raise Invalid, 'Invalid or expired Shopify session token'
  end
end

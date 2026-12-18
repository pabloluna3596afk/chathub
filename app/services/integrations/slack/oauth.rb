class Integrations::Slack::Oauth
  def self.authorize_url(action, state:)
    uri = URI(action)
    query = URI.decode_www_form(uri.query)
    query << ['client_id', GlobalConfigService.load('SLACK_CLIENT_ID', nil)]
    query << ['redirect_uri', Integrations::App.slack_integration_url]
    query << ['state', state]
    uri.query = URI.encode_www_form(query)
    uri.to_s
  end
end

class Captain::Knowledge::PortalVisibility
  def self.filter_responses(responses)
    responses.reject do |response|
      source = response.documentable
      source.is_a?(Captain::Document) && protected_url?(source.external_link)
    end
  end

  def self.protected_url?(url)
    uri = URI.parse(url)
    return false unless uri.is_a?(URI::HTTP) && uri.host.present?

    # Custom-domain requests resolve their portal by host, even when the path names a different slug.
    portal = Portal.find_by('LOWER(custom_domain) = ?', uri.host.downcase)
    portal ||= shared_portal(uri)
    portal.present? && portal.password_protected?
  rescue URI::InvalidURIError
    false
  end

  def self.shared_portal(uri)
    shared_hosts = %w[FRONTEND_URL HELPCENTER_URL].filter_map { |key| URI.parse(ENV.fetch(key, '')).host&.downcase }
    return unless shared_hosts.include?(uri.host.downcase)

    path = URI::DEFAULT_PARSER.unescape(uri.path).squeeze('/')
    match = path.match(%r{\A/hc/([^/]+)(?:/|\z)})
    Portal.find_by(slug: match[1]) if match
  end
  private_class_method :shared_portal
end

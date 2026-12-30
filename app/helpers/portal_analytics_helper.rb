module PortalAnalyticsHelper
  def portal_custom_scripts_allowed?(portal, preview: false, embedded: false)
    return false if preview || embedded || portal.custom_domain.blank?

    host = request.host.downcase.delete_suffix('.')
    host == portal.custom_domain.downcase.delete_suffix('.') && portal_independent_host?(host)
  end

  private

  def portal_independent_host?(host)
    shared_hosts = ENV.values_at('FRONTEND_URL', 'HELPCENTER_URL').compact_blank
                      .map { |url| URI.parse(url).host.to_s.downcase.delete_suffix('.') }
    shared_hosts.present? && shared_hosts.none? { |shared| shared.blank? || host == shared || host.end_with?(".#{shared}") }
  rescue URI::InvalidURIError
    false
  end
end

PortalAnalyticsHelper.prepend_mod_with('PortalAnalyticsHelper')

# Splits an address template into the part that names the server (scheme and host) and the rest.
# Values inserted after the host are encoded; a value inside the host part may only be a host name.
module Variables::AddressTemplate
  HOST_PART = %r{\Ahttps?://[a-z0-9][a-z0-9.-]*(:\d{1,5})?\z}i

  def self.split(template)
    masked = template.gsub(/\{\{.*?\}\}|\{%.*?%\}/m) { |tag| 'X' * tag.length }
    head_length = masked[%r{\A[^/?#]*(?://[^/?#]*)?}].length
    head = template[0, head_length]
    return ['', template] if head.include?('{%')

    [head, template[head_length..]]
  end

  # With a literal scheme, a variable in the host can only produce a host name with an optional port.
  def self.check_host!(head, rendered_head)
    return unless head.match?(%r{\Ahttps?://}i) && head.include?('{{')
    return if rendered_head.match?(HOST_PART)

    raise Variables::DeliveryRenderer::Error.new(status: 'invalid', path: 'endpoint_url')
  end
end

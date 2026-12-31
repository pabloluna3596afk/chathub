# Encodes every interpolated value for an address (:url). Values already passed
# through `url_encode` by the template are left alone.
module Variables::EncodedOutput
  attr_writer :output_encoding

  def render(context)
    value = super
    return value if value.nil? || value == ''
    return value if already_url_encoded?

    text = value.is_a?(Array) ? value.join : value.to_s
    text.match?(/\A\.+\z/) ? text.gsub('.', '%2E') : ERB::Util.url_encode(text)
  end

  private

  def already_url_encoded?
    filters.any? { |name, _args| name == 'url_encode' }
  end
end

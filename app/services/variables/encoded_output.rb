# Encodes every interpolated value for the place it lands in (:url or :json).
# Values already passed through `url_encode` by the template are left alone.
module Variables::EncodedOutput
  attr_writer :output_encoding

  def render(context)
    value = super
    return value if value.nil? || value == ''
    return value if @output_encoding == :url && already_url_encoded?

    text = value.is_a?(Array) ? value.join : value.to_s
    @output_encoding == :json ? json_escape(text) : url_escape(text)
  end

  private

  def already_url_encoded?
    filters.any? { |name, _args| name == 'url_encode' }
  end

  def json_escape(text)
    text.to_json[1..-2]
  end

  def url_escape(text)
    text.match?(/\A\.+\z/) ? text.gsub('.', '%2E') : ERB::Util.url_encode(text)
  end
end

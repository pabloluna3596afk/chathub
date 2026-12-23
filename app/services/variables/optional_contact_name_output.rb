module Variables::OptionalContactNameOutput
  attr_writer :contact_name_fallback

  # An omitted name may be empty; other variables retain normal delivery validation.
  def render(context)
    filter = context.global_filter
    if filter
      context.global_filter = lambda do |value|
        resolved = resolve_contact_name(value)
        resolved.nil? || resolved == '' ? resolved : filter.call(resolved)
      end
    end
    resolve_contact_name(super)
  ensure
    context.global_filter = filter
  end

  def render_to_output_buffer(context, output)
    previous_length = output.length
    super
    output.sub!(/[ \t]+\z/, '') if output.length == previous_length
    output
  end

  private

  def resolve_contact_name(value)
    (value.nil? || value == '') && @contact_name_fallback ? @contact_name_fallback : value
  end
end

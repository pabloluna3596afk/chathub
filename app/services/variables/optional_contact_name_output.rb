module Variables::OptionalContactNameOutput
  # Keep optional empty names recognizable after Liquid assigns them to an alias.
  class MissingName < String; end

  attr_writer :contact_name_fallback, :optional_contact_name

  def render(context)
    filter = context.global_filter
    return super unless optional_contact_name?(context)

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
    optional = optional_contact_name?(context)
    previous_length = output.length
    super
    output.sub!(/[ \t]+\z/, '') if optional && output.length == previous_length
    output
  end

  private

  def optional_contact_name?(context)
    @optional_contact_name || context.evaluate(name).is_a?(MissingName)
  end

  def resolve_contact_name(value)
    value.nil? || value == '' ? @contact_name_fallback || MissingName.new : value
  end
end

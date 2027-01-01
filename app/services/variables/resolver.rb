class Variables::Resolver
  OPTIONAL_CONTACT_NAMES = {
    'contact' => [%w[name], %w[first_name], %w[last_name]],
    'conversation' => [%w[contact_name]]
  }.freeze

  def initialize(drops:, output_encoding: nil)
    @drops = drops
    @output_encoding = output_encoding
  end

  # The legacy send path deliberately retains Liquid's permissive render mode.
  def render(text, protect_code: false)
    template = Liquid::Template.parse(protect_code ? self.class.protect_code(text) : text)
    allow_optional_contact_name(template).render(@drops)
  end

  def preview(text, protect_code: false, diagnose_outputs: false)
    source = protect_code ? self.class.protect_code(text) : text
    template = Liquid::Template.parse(source, error_mode: :strict)
    allow_optional_contact_name(template, keep_missing: true)
    encode_outputs(template)
    value = template.render(@drops)
    template.render(@drops, strict_variables: true, strict_filters: true)
    errors = template.errors
    status = preview_status(value, errors, template)
    status = delivery_status(status, template) if diagnose_outputs
    { status: status, value: status == 'invalid' ? nil : value, errors: errors.map { |error| error.class.name }.uniq }
  rescue Liquid::Error => e
    { status: 'invalid', value: nil, errors: [e.class.name] }
  end

  def self.protect_code(text)
    text.gsub(/`(.*?)`/m, '{% raw %}`\\1`{% endraw %}')
  end

  private

  def encode_outputs(template)
    return unless @output_encoding

    intermediate = intermediate_variables(template)
    Liquid::ParseTreeVisitor.for(template.root).add_callback_for(Liquid::Variable) do |node|
      next if intermediate.key?(node)

      node.extend(Variables::EncodedOutput)
      node.output_encoding = @output_encoding
    end.visit
  end

  # A value stored by assign or capture is encoded once, where it is printed, not when it is stored.
  def intermediate_variables(template)
    found = {}.compare_by_identity
    Liquid::ParseTreeVisitor.for(template.root)
                            .add_callback_for(Liquid::Assign) { |node| found[node.from] = true }
                            .add_callback_for(Liquid::Capture) do |node|
      Liquid::ParseTreeVisitor.for(node).add_callback_for(Liquid::Variable) { |variable| found[variable] = true }.visit
    end.visit
    found
  end

  # Delivery keeps reporting a name that was never stored as missing; only unreadable ones are optional.
  def allow_optional_contact_name(template, keep_missing: false)
    Liquid::ParseTreeVisitor.for(template.root).add_callback_for(Liquid::Variable) do |node|
      node.extend(Variables::OptionalContactNameOutput)
      lookup = node.name
      next unless lookup.is_a?(Liquid::VariableLookup)
      next unless OPTIONAL_CONTACT_NAMES.fetch(lookup.name, []).include?(lookup.lookups)

      drop = @drops[lookup.name]
      next unless drop.respond_to?(:name_unavailable?) && drop.name_unavailable?
      next if keep_missing && drop.name_missing?

      node.optional_contact_name = true
      node.contact_name_fallback = drop.name_fallback
    end.visit
    template
  end

  # Inspect evaluated outputs rather than matching expressions with a regexp.
  # This also catches a nil Drop method inside otherwise nonempty text. Liquid
  # filters (including default) and control flow retain their normal semantics.
  def delivery_status(status, template)
    status == 'value' && missing_output?(template) ? 'missing' : status
  end

  def missing_output?(template)
    missing = false
    template.render(@drops, global_filter: lambda do |input|
      missing = true if input.nil? || input == ''
      input
    end)
    missing
  end

  def preview_status(value, errors, template)
    return 'invalid' if errors.any? { |error| !error.is_a?(Liquid::UndefinedVariable) }
    return 'unavailable' if errors.any? && unavailable_context?(template)
    return 'missing' if errors.any? || value.empty?

    'value'
  end

  def unavailable_context?(template)
    roots = []
    Liquid::ParseTreeVisitor.for(template.root).add_callback_for(Liquid::VariableLookup) { |node| roots << node.name }.visit
    roots.any? { |root| Variables::Catalog::FIELDS.key?(root) && !@drops.key?(root) }
  end
end

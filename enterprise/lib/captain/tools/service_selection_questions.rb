module Captain::Tools::ServiceSelectionQuestions
  private

  # What the customer sees on the button is the name; the value (the reply the team reads) also says what was already chosen:
  # "Limpieza · Ana", "Limpieza · Ana · Consultorio 2". Never a code.
  def selection_values(options)
    selection = @booking_selection
    chosen = { 'person' => [selection.service], 'place' => [selection.service, selection.person] }.fetch(selection.question, []).compact.map(&:name)
    budget = [200 / (chosen.size + 1), 4].max
    options.map { |item| [*chosen, item[:name]].map { |name| name.to_s.squish.truncate(budget) }.join(' · ') }
  end

  def selection_list(options)
    options.map { |item| "#{item[:name]} (#{selection_parameter}=#{item[:id]})" }.join('; ')
  end

  def offer_selection_buttons(conversation, tool_context, options, values)
    attributes = @booking_selection.attributes.stringify_keys
    choices = values.zip(options).to_h { |value, item| [value, attributes.merge(selection_parameter => item[:id])] }
    items = values.zip(options).map { |value, item| Captain::QuickReplies.item(item[:name].to_s.squish.truncate(20), value) }
    offer_buttons(conversation, tool_context, items, choices)
  end

  # Options that share a name cannot be buttons (the reply could not tell them apart). They are listed with a detail that
  # already exists, so the customer answers in words and the assistant uses the id; with no detail the chat goes to a person.
  def repeated_names_question(options)
    shown = options.map { |item| "#{item[:name]}#{" (#{item[:detail]})" if item[:detail]}" }
    return translate('selection_indistinguishable') if shown.uniq.size < options.size

    listed = options.zip(shown).map { |item, label| "#{label} (#{selection_parameter}=#{item[:id]})" }.join('; ')
    "#{translate('selection_question', question: translate("selection_#{@booking_selection.question}"), options: listed)} " \
      "#{translate('selection_repeated')}"
  end
end

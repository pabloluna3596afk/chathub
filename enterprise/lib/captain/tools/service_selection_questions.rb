module Captain::Tools::ServiceSelectionQuestions
  BUTTON_TITLE_LENGTH = 20

  private

  # What the customer sees on the button is the label (the name, and when two options share a name, what tells them apart);
  # the value (the reply the team reads) also says what was already chosen: "Limpieza · Ana", "Limpieza · Ana · Consultorio 2".
  # Never a code.
  def selection_values(options)
    selection = @booking_selection
    chosen = case selection.question
             when 'person' then [selection.service_label]
             when 'place' then [selection.service_label, selection.person_label].compact
             else []
             end
    budget = [200 / (chosen.size + 1), 4].max
    options.map { |item| [*chosen, item[:label]].map { |label| label.to_s(budget) }.join(' · ') }
  end

  def selection_list(options)
    options.map { |item| "#{item[:label]} (#{selection_parameter}=#{item[:id]})" }.join('; ')
  end

  def offer_selection_buttons(conversation, tool_context, options, values)
    attributes = @booking_selection.attributes.stringify_keys
    choices = values.zip(options).to_h { |value, item| [value, attributes.merge(selection_parameter => item[:id])] }
    items = values.zip(selection_titles(options)).map { |value, title| Captain::QuickReplies.item(title, value) }
    offer_buttons(conversation, tool_context, items, choices)
  end

  # Titles fit the 20 letters of a button. When shortening makes two look alike, each gets its position.
  def selection_titles(options)
    titles = options.map { |item| item[:label].to_s(BUTTON_TITLE_LENGTH) }
    return titles if titles.uniq.size == titles.size

    options.each_with_index.map { |item, index| item[:label].numbered(index + 1).to_s(BUTTON_TITLE_LENGTH) }
  end
end

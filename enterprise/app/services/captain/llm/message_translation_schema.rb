class Captain::Llm::MessageTranslationSchema < Schematist::Schema
  array :verbatim_spans, description: 'Exact names, organization names, addresses, contact details, identifiers, filenames, codes, product terms ' \
                                      'and template variables that must remain unchanged. Omit URLs from this list.', of: :string
  string :translation, description: 'Translated prose preserving verbatim_spans, URLs, markdown, line breaks, emojis and numbers exactly.'
end

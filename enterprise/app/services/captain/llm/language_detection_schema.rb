class Captain::Llm::LanguageDetectionSchema < Schematist::Schema
  array :verbatim_entities,
        description: 'Up to 5 short non-prose names, addresses, contact details, identifiers, filenames, codes or their field labels.',
        max_items: 5, of: :string
  string :translatable_text, description: 'Up to the first 10 words of prose after removing verbatim entities and URLs, or an empty string.',
                             max_length: 150
  string :language, description: "BCP 47 language tag of translatable_text, like en, pt-BR or zh-TW; 'und' when empty or ambiguous"
end

# One definition of "find this person" for the general search, the contacts list and the contact pickers.
module ContactSearchable
  extend ActiveSupport::Concern

  # Each one is covered by a trigram index. Adding a column without one makes every search scan the whole account.
  SEARCH_EXPRESSIONS = [
    'contacts.name',
    'contacts.email',
    'contacts.phone_number',
    'contacts.identifier',
    'contacts.document_number',
    "(contacts.additional_attributes ->> 'company_name')"
  ].freeze

  class_methods do
    def text_search(query)
      matcher = TextMatcher.new(query)
      conditions = [matcher.any_of(*SEARCH_EXPRESSIONS)]
      conditions << sanitize_sql_array(['contacts.phone_number LIKE ?', "%#{matcher.phone_digits}%"]) if matcher.phone_digits
      where(conditions.join(' OR '))
    end
  end
end

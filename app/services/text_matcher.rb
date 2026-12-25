# Builds "contains" conditions that ignore accents and case: "jose" finds "José" and the other way round.
#
# The query becomes a regular expression with every spelling of each letter ("j[oóò…]s[eéè…]"). PostgreSQL answers it
# with the same pg_trgm GIN indexes that ILIKE uses, so no unaccented copy of the data or extra index is needed.
class TextMatcher
  # "ñ" counts as "n": people often write "Munoz" or "Nunez" without it, so both spellings find each other.
  LETTER_VARIANTS = {
    'a' => 'áàäâãå', 'e' => 'éèëê', 'i' => 'íìïî', 'o' => 'óòöôõ', 'u' => 'úùüû', 'n' => 'ñ', 'c' => 'ç', 'y' => 'ýÿ'
  }.freeze
  # PostgreSQL rejects huge expressions. A longer query is matched whole with plain ILIKE (exact accents, never cut).
  MAX_QUERY_LENGTH = 100
  # Text stored as "e" + combining accent ("e\u0301") must match too.
  COMBINING_MARKS = '[\u0300-\u036f]*'.freeze
  PHONE_FORMAT = /\A[\d\s().+-]+\z/
  MIN_PHONE_DIGITS = 3

  def initialize(query)
    @query = query.to_s.delete("\0").strip.unicode_normalize(:nfc)
  end

  def pattern
    @pattern ||= @query.downcase.each_char.map { |char| char_pattern(char) }.join
  end

  # SQL condition for the given columns or expressions, which must never come from the user.
  def any_of(*expressions)
    return long_query_condition(expressions) if @query.length > MAX_QUERY_LENGTH

    conditions = expressions.map { |expression| "#{expression} ~* :pattern" }
    ActiveRecord::Base.sanitize_sql_array(["(#{conditions.join(' OR ')})", { pattern: pattern }])
  end

  # Digits of a phone typed with spaces, "+" or a leading zero, as stored numbers (+573001234567) hold them.
  # Nil when the query is not a phone.
  def phone_digits
    return unless @query.match?(PHONE_FORMAT)

    digits = @query.gsub(/\D/, '').sub(/\A0+/, '')
    digits if digits.length >= MIN_PHONE_DIGITS
  end

  private

  def long_query_condition(expressions)
    conditions = expressions.map { |expression| "#{expression} ILIKE :like" }
    like = "%#{ActiveRecord::Base.sanitize_sql_like(@query)}%"
    ActiveRecord::Base.sanitize_sql_array(["(#{conditions.join(' OR ')})", { like: like }])
  end

  def char_pattern(char)
    base = char.unicode_normalize(:nfd).first
    variants = LETTER_VARIANTS[base]
    return Regexp.escape(char) unless variants && (char == base || variants.include?(char))

    "[#{base}#{variants}]#{COMBINING_MARKS}"
  end
end

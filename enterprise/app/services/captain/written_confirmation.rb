# Reads what a customer typed in answer to "Shall I book Thursday 17 at 15:00?" and says whether it is a plain yes to THAT time:
# a yes word, nothing else asked or changed, and any day or time they name is the proposed one. Anything else (another hour,
# another day, a question, a "but") is not a yes to the proposal, so the caller keeps its normal behavior.
#
# It is deliberately strict: a reply that is not recognized as a plain yes only costs the customer one more tap.
# Spanish and English are read (the account language and the other one).
class Captain::WrittenConfirmation
  MAX_LENGTH = 160
  LOCALES = %w[es en].freeze

  YES_WORDS = ['si', 'sii+', 'dale', 'ok', 'okay', 'okey', 'vale', 'listo', 'confirmo', 'confirmado', 'confirmada', 'confirmar', 'claro',
               'perfecto', 'correcto', 'exacto', 'adelante', 'genial', 'bueno', 'de acuerdo', 'por favor', 'reserv(?:a|ala|alo|ame|amela)',
               'agend(?:a|ala|alo|ame|amela)', 'cambiala', 'mueve(?:la)?', 'anotala', 'anotalo', 'yes', 'yep', 'yeah', 'sure', 'confirm',
               'go ahead', 'book it', 'move it', 'sounds good', 'that works', 'works for me', 'fine',
               'de una', 'ya', 'hagale', 'sip', 'simon', 'esta bien', 'bien', 'pongame', 'ponga', 'va', 'sale', 'obvio', 'yup', 'yes please',
               'emojiyes'].freeze
  YES = /\b(?:#{YES_WORDS.join('|')})\b/
  # Words that turn a yes into something else: a negation, a change of mind, a condition or a question.
  NOT_A_PLAIN_YES_WORDS = ['no', 'nope', 'pero', 'mejor', 'en vez', 'en lugar', 'otro', 'otra', 'otros', 'otras', 'aunque', 'sin embargo',
                           'mas tarde', 'mas temprano', 'antes de', 'despues de', 'espera', 'esperame', 'un momento', 'momento', 'cuanto',
                           'cuesta', 'precio', 'cual', 'cuando', 'donde', 'como', 'por que', 'but', 'instead', 'rather', 'other', 'another',
                           'later', 'earlier', 'actually', 'however', 'wait', 'hold on', 'how much', 'what', 'which', 'when', 'where',
                           'why'].freeze
  EMOJI_YES = /[\u{1F44D}\u{1F44C}\u2705\u2714\u{1F919}\u{1F64C}]\uFE0F?/
  NOT_A_PLAIN_YES = /\b(?:#{NOT_A_PLAIN_YES_WORDS.join('|')})\b/
  TURNS_DOWN_WORDS = ['no', 'nope', 'mejor', 'otro', 'otra', 'otros', 'otras', 'en vez', 'en lugar', 'prefiero', 'cambia', 'cambiar', 'cancela',
                      'cancelar', 'olvidalo', 'deja', 'instead', 'rather', 'other', 'another', 'cancel', 'never mind', 'forget'].freeze
  TURNS_DOWN = /\b(?:#{TURNS_DOWN_WORDS.join('|')})\b/
  CONDITION = /\b(?:pero|but|aunque|espera|esperame|wait|hold on|mas tarde|mas temprano|later|earlier)\b/
  HARMLESS_NO = /\bno (?:hay )?(?:problema|importa|pasa nada)\b|\bno problem\b|\bno worries\b/

  NUMBER_WORDS = { 'una' => 1, 'un' => 1, 'dos' => 2, 'tres' => 3, 'cuatro' => 4, 'cinco' => 5, 'seis' => 6, 'siete' => 7, 'ocho' => 8,
                   'nueve' => 9, 'diez' => 10, 'once' => 11, 'doce' => 12, 'one' => 1, 'two' => 2, 'three' => 3, 'four' => 4, 'five' => 5,
                   'six' => 6, 'seven' => 7, 'eight' => 8, 'nine' => 9, 'ten' => 10, 'eleven' => 11, 'twelve' => 12 }.freeze
  NUMBER_WORD = NUMBER_WORDS.keys.join('|')
  MINUTES_WORDS = { 'y media' => 30, 'y cuarto' => 15, 'thirty' => 30, 'half past' => 30 }.freeze
  PART_OF_DAY = { 'manana' => :morning, 'morning' => :morning, 'tarde' => :afternoon, 'afternoon' => :afternoon,
                  'noche' => :evening, 'evening' => :evening, 'tonight' => :evening }.freeze
  RELATIVE_DAYS = { 'pasado manana' => 2, 'day after tomorrow' => 2, 'manana' => 1, 'tomorrow' => 1, 'hoy' => 0, 'today' => 0 }.freeze
  RELATIVE_OTHER = /\b(proxim[oa]s?|semana|mes|next|week|month|weekend|finde|fin de semana)\b/
  MERIDIEM = /(?:\s*(a\.?m\.?|p\.?m\.?))?/

  # `time` is the proposed start in the business timezone, `today` the business date now.
  def self.plain_yes?(text, time:, today:, locale: 'es')
    new(text, time: time, today: today, locale: locale).plain_yes?
  end

  # Looser reading for when the model already passed the exact proposed time: the customer's words only have to fit it. They may
  # say it in any way ("nos vemos", "sí, ¿dónde queda?") as long as they do not turn it down, name another day or hour, or only ask.
  def self.fits?(text, time:, today:, locale: 'es')
    new(text, time: time, today: today, locale: locale).fits?
  end

  # Whether the text turns down or changes the time that was agreed (so an agreed time no longer stands).
  def self.turns_down?(text)
    I18n.transliterate(text.to_s.downcase).gsub(HARMLESS_NO, ' ').match?(TURNS_DOWN)
  end

  def initialize(text, time:, today:, locale: 'es')
    @raw = text.to_s
    @time = time
    @today = today
    @locale = locale.to_s[0, 2]
  end

  def plain_yes?
    return false if @raw.blank? || @raw.length > MAX_LENGTH || @raw.match?(/[?¿]/)

    text = normalize(@raw.gsub(EMOJI_YES, ' emojiyes ')).gsub(HARMLESS_NO, ' ')
    return false if text.match?(NOT_A_PLAIN_YES) || !text.match?(YES)

    names_only_the_proposal?(text)
  end

  def fits?
    return false if @raw.blank? || self.class.turns_down?(@raw)

    text = normalize(@raw.gsub(EMOJI_YES, ' emojiyes ')).gsub(HARMLESS_NO, ' ')
    return false if @raw.match?(/[?¿]/) && !text.match?(YES)
    return false if text.match?(CONDITION)

    mentions = without_proposed_time(text)
    mentions.present? && !mentions.match?(RELATIVE_OTHER)
  end

  private

  def normalize(value)
    I18n.transliterate(value.to_s.downcase).gsub(%r{[^a-z0-9:/.\-+ ]}, ' ').squish
  end

  # Takes every mention of a time or date out of the text; false when one of them is not the proposed one or when digits are left over.
  def names_only_the_proposal?(text)
    work = without_proposed_time(text)
    work.present? && !work.match?(RELATIVE_OTHER) && !work.match?(/\d/)
  end

  # The text (always padded, so never empty) without the mentions of the proposed time; nil when one of them is another time.
  def without_proposed_time(text)
    work = " #{text} "
    [:relative_days, :weekdays, :dates, :clock_times, :hour_words, :day_and_month, :parts_of_day].each do |kind|
      work = send(kind, work)
      return nil if work.nil?
    end
    work
  end

  # Each method returns the text without the mentions it understood, or nil when one is not the proposed time.
  def relative_days(work)
    RELATIVE_DAYS.each do |word, offset|
      pattern = /\b#{word}\b(?!\s+(?:por la|en la|de la))/
      next unless work.match?(pattern)
      return nil unless @time.to_date == @today + offset

      work = work.gsub(pattern, ' ')
    end
    work
  end

  def weekdays(work)
    names = day_names(:weekdays, :weekdays_short)
    found = work.scan(/\b(#{names.keys.join('|')})\b/).flatten
    return work if found.empty?
    return nil unless found.all? { |name| names[name] == @time.wday }

    work.gsub(/\b(#{names.keys.join('|')})\b\.?/, ' ')
  end

  # 17/01, 17-01-2027
  def dates(work)
    pattern = %r{\b(\d{1,2})[/-](\d{1,2})(?:[/-]\d{2,4})?\b}
    work.scan(pattern).each do |a, b|
      day_and_month = [a.to_i, b.to_i]
      return nil unless day_and_month == [@time.day, @time.month] || day_and_month == [@time.month, @time.day]
    end
    work.gsub(pattern, ' ')
  end

  # 15:00, 3:30 pm, 15h, 3 pm, "a las 3", "at 3"
  CLOCK = /\b(?:(?:a\s+las?|at)\s+(\d{1,2})(?:\s*[:.h]\s*(\d{2}))?|(\d{1,2})\s*[:.h]\s*(\d{2})|
            (\d{1,2})(?=\s*(?:hs|hrs|h|horas|am|pm|a\.?m\.?|p\.?m\.?)\b))
            (?:\s*(a\.?m\.?|p\.?m\.?))?(?:\s*(?:hs|hrs|h|horas))?\b/x

  def clock_times(work)
    work.to_enum(:scan, CLOCK).map { Regexp.last_match }.each do |match|
      hour = (match[1] || match[3] || match[5]).to_i
      minute = (match[2] || match[4]).to_i
      return nil unless clock_matches?(hour, minute, match[6])
    end
    work.gsub(CLOCK, ' ')
  end

  def hour_words(work)
    pattern = /\b(?:a las?|at)\s+(#{NUMBER_WORD})(?:\s+(y media|y cuarto))?#{MERIDIEM}\b/o
    match = work.match(pattern)
    return work unless match

    minutes = MINUTES_WORDS.fetch(match[2].to_s, 0)
    return nil unless clock_matches?(NUMBER_WORDS.fetch(match[1]), minutes, match[3])

    work.sub(pattern, ' ')
  end

  # "el 17", "17 de enero", "january 17", "jan 17"
  def day_and_month(work)
    months = day_names(:months, :months_short)
    names = months.keys.join('|')
    pattern = /\b(?:(\d{1,2})\s+(?:de\s+)?(#{names})|(#{names})\s+(\d{1,2})|el\s+(\d{1,2}))\b/
    work.to_enum(:scan, pattern).map { Regexp.last_match }.each do |match|
      day, month = day_and_month_of(match, months)
      return nil unless day == @time.day && (month.nil? || month == @time.month - 1)
    end
    work.gsub(pattern, ' ')
  end

  def day_and_month_of(match, months)
    parts = match.captures.compact
    [parts.find { |part| part.match?(/\A\d+\z/) }.to_i, months[parts.find { |part| part.match?(/[a-z]/) }]]
  end

  def parts_of_day(work)
    PART_OF_DAY.each do |word, part|
      pattern = /\b(?:por la|en la|de la|in the|this)\s+#{word}\b|\b#{word}\b/
      next unless work.match?(pattern)
      return nil unless part == day_part

      work = work.gsub(pattern, ' ')
    end
    work
  end

  def clock_matches?(hour, minute, meridiem)
    return false unless hour <= 23 && minute == @time.min

    case meridiem.to_s.delete('.')
    when 'pm' then (hour % 12) + 12 == @time.hour
    when 'am' then hour % 12 == @time.hour
    else hour % 12 == @time.hour % 12 && (hour == @time.hour || hour <= 12)
    end
  end

  def day_part
    return :morning if @time.hour < 12

    @time.hour < 18 ? :afternoon : :evening
  end

  # { "jueves" => 4, "jue" => 4 }: names of both languages, with and without accents, full and short.
  def day_names(full_key, short_key)
    (LOCALES | [@locale]).each_with_object({}) do |locale, names|
      [full_key, short_key].each do |key|
        list = I18n.t("captain.appointments.#{key}", locale: locale, default: [])
        Array(list).each_with_index { |name, index| names[I18n.transliterate(name.to_s.downcase)] = index }
      end
    end
  end
end

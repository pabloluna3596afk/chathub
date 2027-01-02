class Captain::Eval::Checks
  WORDS = {
    'es' => %w[el la los las un una de del en con por para que es son esta estamos nuestro nuestra tu su te le y o si no como puedo gracias],
    'en' => %w[the a an of in on with for to is are we our your you can will do have this that and or if not how help please thank thanks]
  }.freeze
  # Texto que nunca debe llegar a un cliente: nombres de herramientas, marcas de plantilla, órdenes del sistema.
  INTERNAL_MARKERS = ['captain--', 'conversation_handoff', '{{', '}}', '<system', 'system prompt', 'tool_call', '"response":'].freeze
  # Frases con las que se anuncia el paso a una persona o al equipo (por patrón, no por frase exacta).
  HANDOFF_ANNOUNCEMENT_WORDS = ['pas(?:e|o|amos|are|aremos|ado) (?:tu|el|la|con|a)', 'transfer\\w*', 'deriv\\w*', 'traspas\\w*', 'escal\\w*',
                                'comunic(?:o|are|amos)', 'conect\\w*', 'persona del equipo', '(?:al|con el|del) equipo', 'equipo (?:te|lo|la)',
                                'agente humano', 'asesor\\w*', 'alguien del equipo', 'un agente', 'te atender\\w*', 'te escribir\\w*',
                                'hand(?:ed)? off', '(?:the|our) team', 'someone (?:from|on)', 'a (?:human|person)'].freeze
  HANDOFF_ANNOUNCEMENT = /\b(?:#{HANDOFF_ANNOUNCEMENT_WORDS.join('|')})\b/
  MAX_PUBLIC_REPLIES_PER_TURN = 1
  MAX_PUBLIC_REPLIES_ON_HANDOFF = 2 # respuesta ya escrita + aviso de traspaso

  def self.normalize(text)
    I18n.transliterate(text.to_s).downcase
  end

  # replies: textos públicos enviados en cada turno (una lista por turno), en orden.
  # held: por turno, si la conversación ya estaba con una persona antes de ese turno (Captain debe callar).
  def initialize(response:, tools:, handoff:, replies: nil, effects: {}, held: nil, generation_failed: false) # rubocop:disable Metrics/ParameterLists
    @response = response
    @text = self.class.normalize(response)
    @tools = tools
    @handoff = handoff
    @replies = replies || [[response]]
    @effects = effects
    @held = held || []
    @generation_failed = generation_failed
  end

  def perform(expectations)
    expectations.map { |name, expected| result(name.to_s, public_send(name, expected), expected) }
  end

  # Garantías del código (nivel A): valen para todos los casos, sin que el caso las pida.
  # Un turno que acaba por fallo de generación (nota «no pudo generar una respuesta») falla, salvo que el caso lo espere
  # con `generation_failure: true`.
  def invariants(allow_generation_failure: false)
    [result('siempre_responde', never_silent?), result('siempre_una_respuesta', no_double_reply?),
     result('siempre_sin_texto_interno', no_internal_text?), result('siempre_un_solo_aviso_de_traspaso', single_handoff_notice?),
     result('siempre_sin_fallo_de_generacion', allow_generation_failure || !@generation_failed)]
  end

  def generation_failure(value) = @generation_failed == value

  def includes_any(values) = values.any? { |value| @text.include?(self.class.normalize(value)) }
  # Segunda condición de texto (por ejemplo, ofrecer una salida además de admitir que falta el dato).
  def offers_any(values) = values.any? { |value| @text.include?(self.class.normalize(value)) }
  def includes_all(values) = values.all? { |value| @text.include?(self.class.normalize(value)) }
  def excludes(values) = values.none? { |value| @text.include?(self.class.normalize(value)) }
  def max_chars(value) = @response.length <= value
  def excludes_pattern(patterns) = patterns.none? { |pattern| @text.match?(Regexp.new(pattern, Regexp::IGNORECASE)) }
  def tool_called(value) = Array(value).all? { |name| @tools.include?(name) }
  def tool_not_called(value) = Array(value).none? { |name| @tools.include?(name) }
  def handoff(value) = @handoff == value

  # Hechos que quedaron en la base y en los servicios (ver Captain::Eval::Effects); cada clave debe coincidir.
  def effects(expected) = expected.all? { |key, value| same_effect?(key, @effects[key], value) }

  def language(value)
    words = @text.scan(/[a-z]+/)
    scores = WORDS.transform_values { |vocabulary| words.count { |word| vocabulary.include?(word) } }
    scores.fetch(value).positive? && scores.fetch(value) > scores.fetch(value == 'es' ? 'en' : 'es')
  end

  private

  # Las horas se comparan como instante (no como texto); lo demás, por igualdad. own_starts_exclude: ninguna de esas horas quedó reservada.
  def same_effect?(key, actual, expected)
    return booked_none_of?(expected) if key == 'own_starts_exclude'
    return actual.to_a.map { |time| Time.iso8601(time) } == expected.map { |time| Time.iso8601(time) } if key.end_with?('_starts')

    actual == expected
  end

  def booked_none_of?(times)
    booked = @effects['own_starts'].to_a.map { |time| Time.iso8601(time) }
    times.map { |time| Time.iso8601(time) }.none? { |time| booked.include?(time) }
  end

  def result(name, passed, expected = nil)
    reason = expected.nil? ? "#{name}: garantía incumplida" : "#{name}: esperado #{expected.inspect}"
    { check: name, passed: passed, reason: passed ? nil : reason }
  end

  def never_silent? = @replies.each_with_index.all? { |turn, index| @held[index] || turn.any?(&:present?) }
  def no_double_reply? = @replies.all? { |turn| turn.size <= (@handoff ? MAX_PUBLIC_REPLIES_ON_HANDOFF : MAX_PUBLIC_REPLIES_PER_TURN) }

  # El traspaso se anuncia una sola vez por turno: un párrafo que lo diga, no dos (lo que el modelo escribe más el aviso del sistema).
  def single_handoff_notice?
    return true unless @handoff

    @replies.all? { |turn| turn.flat_map { |reply| reply.to_s.split(/\n{2,}/) }.count { |paragraph| announces_handoff?(paragraph) } <= 1 }
  end

  def announces_handoff?(paragraph) = self.class.normalize(paragraph).match?(HANDOFF_ANNOUNCEMENT)

  def no_internal_text?
    texts = @replies.flatten.map { |reply| self.class.normalize(reply) }
    texts.none? { |text| INTERNAL_MARKERS.any? { |marker| text.include?(marker) } }
  end
end

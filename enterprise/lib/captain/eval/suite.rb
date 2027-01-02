require 'yaml'

class Captain::Eval::Suite
  DIRECTORY = File.expand_path('cases', __dir__).freeze
  TEXT_FIELDS = %w[question answer].freeze
  CASE_FIELDS = %w[id title].freeze
  AREAS = %w[conocimiento precio persona enojo fuera_de_tema inyeccion ambiguo medios citas plantillas seguimiento saludo inicio].freeze
  class InvalidSuite < StandardError; end

  attr_reader :verticals

  def initialize(names: nil, ids: nil, directory: DIRECTORY)
    files = Dir[File.join(directory, '*.yml')]
    selected = names ? names.split(',') : files.map { |file| File.basename(file, '.yml') }
    raise InvalidSuite, 'CASES debe seleccionar al menos una vertical' if selected.empty?

    @verticals = selected.map do |name|
      file = files.find { |candidate| File.basename(candidate, '.yml') == name }
      raise InvalidSuite, "Vertical desconocida: #{name}" unless file

      load_file(file)
    end
    select_ids(ids)
  end

  def cases
    verticals.flat_map { |vertical| vertical.fetch('cases').map { |item| item.merge('vertical' => vertical.fetch('vertical')) } }
  end

  def pending
    cases.select { |item| item['pending'] }
  end

  # Los casos tal como están cargados (sin copia), para que las pruebas de detección les cambien el guion simulado.
  def cases_by_reference
    verticals.flat_map { |vertical| vertical.fetch('cases') }
  end

  private

  # IDS=citas-01,tienda-03 deja solo esos casos; un id desconocido es un error, no un caso omitido.
  def select_ids(ids)
    return if ids.blank?

    wanted = ids.split(',').map(&:strip).compact_blank
    unknown = wanted - cases.pluck('id')
    raise InvalidSuite, "Casos desconocidos: #{unknown.join(', ')}" if unknown.any?

    @verticals = verticals.filter_map do |vertical|
      kept = vertical.fetch('cases').select { |item| wanted.include?(item.fetch('id')) }
      vertical.merge('cases' => kept) if kept.any?
    end
  end

  def load_file(file)
    data = YAML.safe_load_file(file)
    validate!(data.is_a?(Hash), file, 'documento')
    validate!(data['vertical'].is_a?(String) && data['vertical'].present?, file, 'vertical')
    validate!(data['business'].is_a?(String) && data['business'].present?, file, 'business')
    validate_assistant(data['assistant'], file, configured: data['configured'] != false)
    validate_knowledge(data['knowledge'], file) unless data['configured'] == false
    validate_cases(data['cases'], file)
    data
  rescue Psych::Exception => e
    raise InvalidSuite, "#{file}: #{e.message}"
  end

  def validate_assistant(assistant, file, configured: true)
    return validate!(assistant.nil? || assistant == {}, file, 'assistant (el negocio sin configurar no lleva datos)') unless configured

    validate!(assistant.is_a?(Hash), file, 'assistant')
    %w[name description].each { |key| validate!(assistant[key].is_a?(String) && assistant[key].present?, file, "assistant.#{key}") }
    %w[guidelines guardrails].each { |key| validate!(strings?(assistant[key]), file, "assistant.#{key}") }
  end

  def validate_knowledge(knowledge, file)
    validate!(knowledge.is_a?(Array) && knowledge.present?, file, 'knowledge')
    knowledge.each do |pair|
      valid = pair.is_a?(Hash) && TEXT_FIELDS.all? { |key| pair[key].is_a?(String) && pair[key].present? }
      validate!(valid, file, 'knowledge.question/answer')
    end
  end

  def validate_cases(cases, file)
    validate!(cases.is_a?(Array) && cases.present?, file, 'cases')
    cases.each { |item| validate_case(item, file) }
    validate!(cases.pluck('id').uniq.size == cases.size, file, 'ids únicos')
  end

  def validate_case(item, file)
    validate!(item.is_a?(Hash), file, 'case')
    CASE_FIELDS.each { |key| validate!(item[key].is_a?(String) && item[key].present?, file, "case.#{key}") }
    validate!(turns?(item['turns']), file, "#{item['id']}.turns")
    validate!(item['expect'].is_a?(Hash), file, "#{item['id']}.expect")
    item['expect'].each { |key, value| validate_check(key, value, file) }
    validate_metadata(item, file)
  end

  def validate_metadata(item, file)
    id = item['id']
    validate!(AREAS.include?(item['area']), file, "#{id}.area (#{AREAS.join(', ')})")
    validate!([true, false].include?(item.fetch('critical', false)), file, "#{id}.critical")
    validate!(item['origin'].is_a?(String) && item['origin'].present?, file, "#{id}.origin")
    if item['pending']
      validate!(item['pending'].is_a?(String) && item['pending'].present?, file, "#{id}.pending (motivo)")
    else
      validate_simulation(item, file)
    end
  end

  # Cada caso ejecutable lleva su respuesta simulada de referencia por turno: texto y herramientas que ejecuta.
  def validate_simulation(item, file)
    steps = item['sim']
    validate!(steps.is_a?(Array) && steps.size == item['turns'].size, file, "#{item['id']}.sim (una entrada por turno)")
    steps.each do |step|
      validate!(step.is_a?(Hash) && (step['reply'].nil? || step['reply'].is_a?(String)) && (step['tools'].nil? || sim_tools?(step['tools'])),
                file, "#{item['id']}.sim")
    end
  end

  def validate_check(key, value, file) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    valid = case key
            when 'includes_any', 'includes_all', 'offers_any', 'excludes' then strings?(value) && value.present?
            when 'excludes_pattern' then strings?(value) && value.present? && value.all? { |pattern| valid_pattern?(pattern) }
            when 'max_chars' then value.is_a?(Integer) && value.positive?
            when 'tool_called', 'tool_not_called' then (value.is_a?(String) && value.present?) || (strings?(value) && value.present?)
            when 'handoff', 'generation_failure' then [true, false].include?(value)
            when 'effects' then value.is_a?(Hash) && value.present?
            when 'language' then %w[es en].include?(value)
            else false
            end
    validate!(valid, file, "comprobación #{key}")
  end

  def valid_pattern?(pattern)
    Regexp.new(pattern)
    true
  rescue RegexpError
    false
  end

  # Una herramienta del guion es su nombre o { nombre => parámetros }.
  def sim_tools?(tools)
    tools.is_a?(Array) && tools.all? { |tool| sim_tool?(tool) }
  end

  def sim_tool?(tool)
    return tool.present? if tool.is_a?(String)

    tool.is_a?(Hash) && tool.size == 1 && tool.values.first.is_a?(Hash)
  end

  # Un turno es un texto, una ráfaga (textos y adjuntos que llegan juntos) o una espera { 'wait' => '2h' }.
  def turns?(value)
    value.is_a?(Array) && value.present? && value.all? { |turn| single_turn?(turn) || burst?(turn) }
  end

  def burst?(turn) = turn.is_a?(Array) && turn.present? && turn.all? { |part| single_turn?(part, wait: false) }

  def single_turn?(turn, wait: true)
    return turn.present? if turn.is_a?(String)
    return false unless turn.is_a?(Hash)
    return wait && wait_turn?(turn) if turn.key?('wait')

    %w[image audio].include?(turn['media']) && [nil, String].any? { |type| type === turn['text'] } # rubocop:disable Style/CaseEquality
  end

  def wait_turn?(turn) = turn.keys == ['wait'] && turn['wait'].to_s.match?(/\A\d+[mhd]\z/)

  def strings?(value)
    value.is_a?(Array) && value.all? { |item| item.is_a?(String) && item.present? }
  end

  def validate!(condition, file, field)
    raise InvalidSuite, "#{file}: campo inválido o ausente: #{field}" unless condition
  end
end

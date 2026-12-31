require 'fileutils'

# Informe de una corrida: resumen por área y negocio, coste con las tarifas de pricing.yml y las transcripciones
# (JSON y Markdown) para que las juzgue un lector aparte.
class Captain::Eval::Report
  EXECUTED = %w[pass fail].freeze

  def initialize(results:, started_at:, budget:, settings: {}, directory: Rails.root.join('tmp/captain_eval'))
    @results = results
    @started_at = started_at
    @finished_at = Time.current
    @budget = budget
    @settings = settings
    @directory = directory
  end

  def write
    FileUtils.mkdir_p(@directory)
    stamp = @started_at.strftime('%Y%m%d-%H%M%S')
    path = File.join(@directory, "report-#{stamp}")
    data = to_h
    File.write("#{path}.json", JSON.pretty_generate(data))
    File.write("#{path}.md", markdown(data))
    transcripts = File.join(@directory, "transcripts-#{stamp}")
    File.write("#{transcripts}.json", JSON.pretty_generate(transcript_data))
    File.write("#{transcripts}.md", transcript_markdown)
    { markdown: "#{path}.md", json: "#{path}.json", transcripts: "#{transcripts}.json", transcripts_markdown: "#{transcripts}.md",
      totals: data[:totals], usage: data[:usage] }
  end

  def to_h
    { started_at: @started_at.iso8601, finished_at: @finished_at.iso8601, settings: @settings, totals: totals,
      by_vertical: grouped_summary(:vertical), by_area: grouped_summary(:area), usage: usage, cases: @results.map { |item| item.except(:turns) } }
  end

  private

  def executed = @results.select { |item| EXECUTED.include?(item[:status]) }

  def totals
    passed = executed.count { |item| item[:passed] }
    { total: @results.size, executed: executed.size, passed: passed, failed: executed.size - passed,
      pending: count_status('pending'), not_run: count_status('not_run'),
      pass_percent: executed.empty? ? 0 : (100.0 * passed / executed.size).round(2) }
  end

  def count_status(status) = @results.count { |item| item[:status] == status }

  def grouped_summary(key)
    executed.group_by { |item| item[key] }.transform_values do |items|
      passed = items.count { |item| item[:passed] }
      { executed: items.size, passed: passed, pass_percent: (100.0 * passed / items.size).round(2) }
    end
  end

  def usage
    { cost_usd: @budget.spent_usd.to_s, limit_usd: @budget.limit_usd.to_s, tokens: @budget.tokens, failed_requests: @budget.failed_requests,
      attempts: executed.sum { |item| item[:attempts].size }, stopped_by_budget: @results.any? { |item| item[:status] == 'not_run' } }
  end

  def markdown(data)
    lines = header(data)
    lines.concat(group_table('Por negocio', data[:by_vertical]), group_table('Por área', data[:by_area]))
    lines.push('', '## Casos', '', '| Caso | Origen | Resultado | Detalle |', '| --- | --- | --- | --- |')
    lines.concat(@results.map { |item| case_row(item) })
    "#{lines.join("\n")}\n"
  end

  def header(data)
    totals = data[:totals]
    ['# Evaluación Captain', '', "Inicio: #{data[:started_at]}", "Configuración: #{@settings.to_json}", '',
     "Ejecutados: #{totals[:executed]} · aprobados: #{totals[:passed]} (#{totals[:pass_percent]} %) · " \
     "pendientes: #{totals[:pending]} · sin correr por tope: #{totals[:not_run]}", '',
     "Coste (USD): #{data[:usage][:cost_usd]} de #{data[:usage][:limit_usd]}; tokens: #{data[:usage][:tokens].to_json}"]
  end

  def group_table(title, groups)
    ['', "## #{title}", '', '| Grupo | Aprobados | Porcentaje |', '| --- | --- | --- |'] +
      groups.map { |group, totals| "| #{group} | #{totals[:passed]}/#{totals[:executed]} | #{totals[:pass_percent]} % |" }
  end

  def case_row(item)
    detail = %w[pending not_run].include?(item[:status]) ? item[:reason] : failures(item).join('; ')
    "| #{item[:id]} | #{item[:origin]} | #{item[:status].upcase} | #{cell(detail)} |"
  end

  def failures(item)
    item[:attempts].flat_map { |attempt| Array(attempt[:checks]).reject { |check| check[:passed] }.pluck(:reason) << attempt[:error] }.compact.uniq
  end

  def cell(text) = ERB::Util.html_escape(text.to_s).gsub('|', '&#124;').gsub(/\r?\n/, '<br>')

  def transcript_data
    @results.reject { |item| item[:attempts].empty? }.map do |item|
      { id: item[:id], vertical: item[:vertical], critical: item[:critical], customer_turns: item[:turns],
        attempts: item[:attempts].map { |attempt| attempt.slice(:replies, :tools, :handoff, :notes, :meta_calls, :usage, :error, :passed) } }
    end
  end

  def transcript_markdown
    lines = ['# Transcripciones de la evaluación', '', 'Para leer aparte: marcar cada intento como correcto, dudoso o incorrecto.', '']
    transcript_data.each do |item|
      lines << "## #{item[:id]} (#{item[:vertical]})#{' · crítico' if item[:critical]}"
      item[:attempts].each_with_index { |attempt, index| lines.concat(attempt_lines(item, attempt, index + 1)) }
    end
    "#{lines.join("\n")}\n"
  end

  def turn_text(turn)
    parts = turn.is_a?(Array) ? turn : [turn]
    parts.map do |part|
      next part unless part.is_a?(Hash)

      part['wait'] ? "(pasa #{part['wait']} sin que el cliente escriba)" : "[#{part['media']}] #{part['text']}".strip
    end.join(' / ')
  end

  def attempt_lines(item, attempt, number)
    tools = Array(attempt[:tools]).join(', ').presence || 'ninguna'
    lines = ["### Intento #{number} · #{attempt[:passed] ? 'PASA' : 'FALLA'} · herramientas: #{tools}"]
    item[:customer_turns].zip(Array(attempt[:replies])).each do |customer, replies|
      lines << "**Cliente:** #{turn_text(customer)}"
      lines << "**Captain:** #{Array(replies).join(' // ').presence || '(sin respuesta)'}"
    end
    lines << "_Error: #{attempt[:error]}_" if attempt[:error]
    lines << ''
  end
end

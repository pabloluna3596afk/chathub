# Prepares a JSON body template so every interpolated value stays one JSON value:
# inside a string it is escaped; outside a string it is inserted as JSON (a valid JSON
# value as it is, anything else as a complete quoted string).
module Variables::JsonBodyTemplate
  OUTPUT = /\{\{(-?)(.*?)(-?)\}\}/m
  TOKENS = /\{\{.*?\}\}|\{%.*?%\}|[^{]+|\{/m

  # Liquid filters the prepared template calls; they are only reachable from templates prepared here.
  module Filters
    def captain_json_in(value)
      return value if value.nil? || value == ''

      text = value.is_a?(Array) ? value.join : value.to_s
      text.to_json[1..-2]
    end

    def captain_json_out(value)
      return value if value.nil? || value == ''

      Variables::JsonBodyTemplate.json_value(value)
    end
  end

  Liquid::Template.register_filter(Filters)

  def self.prepare(template)
    states = output_states(template)

    index = -1
    template.gsub(OUTPUT) do
      index += 1
      expression = Regexp.last_match(2).strip
      # Text collected by a capture is encoded once, where the captured variable is printed.
      next Regexp.last_match(0) if expression.empty? || states[index] == :captured

      "{{#{Regexp.last_match(1)} #{expression} | captain_json_#{direction(states[index])} #{Regexp.last_match(3)}}}"
    end
  end

  def self.direction(inside) = inside ? 'in' : 'out'

  def self.json_value(value)
    return value.to_json if [true, false].include?(value) || value.is_a?(Numeric) || value.is_a?(Hash) || value.is_a?(Array)

    text = value.to_s
    JSON.parse(text).to_json
  rescue JSON::ParserError
    text.to_json
  end

  # For each {{ }} in order: :captured when it sits inside a capture, otherwise whether it sits inside a JSON string.
  # When the quotes outside captures do not balance (for example when branches of a condition open or close strings
  # differently) the position cannot be known; every value outside a capture then stays escaped as text, which can
  # never add a key.
  def self.output_states(template)
    states, unbalanced = scan_states(template)
    return states unless unbalanced

    states.map { |state| state == :captured ? state : true }
  end

  def self.scan_states(template)
    inside = false
    depth = 0
    states = []
    template.scan(TOKENS) do
      token = Regexp.last_match(0)
      if token.start_with?('{{')
        states << (depth.positive? ? :captured : inside)
      elsif token.start_with?('{%')
        depth = capture_depth(token, depth)
      elsif depth.zero?
        inside = scan_quotes(token, inside)
      end
    end
    [states, inside]
  end

  def self.capture_depth(tag, depth)
    return depth + 1 if tag.match?(/\A\{%-?\s*capture\b/)
    return [depth - 1, 0].max if tag.match?(/\A\{%-?\s*endcapture\b/)

    depth
  end

  def self.scan_quotes(text, inside)
    escaped = false
    text.each_char do |char|
      if escaped then escaped = false
      elsif inside && char == '\\' then escaped = true
      elsif char == '"' then inside = !inside
      end
    end
    inside
  end
end

require 'active_support/testing/time_helpers'

# Reloj simulado de un caso: congela la hora en un instante y solo avanza cuando el laboratorio lo pide
# (al ejecutar un trabajo programado para más tarde o al «dejar pasar» un rato). Nunca retrocede.
class Captain::Eval::Clock
  include ActiveSupport::Testing::TimeHelpers

  def initialize(start)
    @start = start.is_a?(String) ? Time.iso8601(start) : start
  end

  def run
    travel_to(@start)
    yield self
  ensure
    travel_back
  end

  def now = Time.current

  def to(time)
    travel_to(time) if time > now
  end

  def tick(seconds = 1) = to(now + seconds)
end

# Anota qué herramientas ejecuta Captain durante un intento, sin cambiar su comportamiento.
# Solo actúa mientras hay un registro abierto con ToolTrace.with; fuera de la evaluación no hace nada.
# El registro es del proceso, no del hilo: el SDK puede ejecutar las herramientas en otro hilo.
module Captain::Eval::ToolTrace
  MUTEX = Mutex.new

  class << self
    def install!
      return if Captain::Tools::BasePublicTool <= Recorder

      Captain::Tools::BasePublicTool.prepend(Recorder)
    end

    def with
      MUTEX.synchronize { @entries = [] }
      yield
      MUTEX.synchronize { @entries.tap { @entries = nil } }
    ensure
      MUTEX.synchronize { @entries = nil }
    end

    def record(name)
      MUTEX.synchronize { @entries&.push(name.to_s.split('--').last) }
    end
  end

  module Recorder
    def execute(tool_context, **params)
      # A handoff the tool itself refused (it asks the assistant to offer a person first) transferred nothing.
      return super.tap { |result| Captain::Eval::ToolTrace.record(refused_handoff?(result) ? 'handoff_refused' : name) } if handoff_tool?

      Captain::Eval::ToolTrace.record(name)
      super
    end

    private

    def handoff_tool? = is_a?(Captain::Tools::HandoffTool)

    def refused_handoff?(result)
      result.to_s == Captain::Tools::HandoffTool::OFFER_FIRST
    end
  end
end

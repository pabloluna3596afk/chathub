# Turns text into the 256-number vector. Reuses Captain's embedding service (same provider, same key, same tracing);
# the 1,536-number answer is cut to its first 256 and renormalised, which is how OpenAI itself shortens these models.
# The call is recorded for the account as an internal usage event with zero units: it costs us a few cents, it does not
# spend the customer's plan.
class LabelLearning::Embedder
  class Failed < StandardError; end

  def initialize(account_id)
    @account_id = account_id
  end

  def call(text)
    vector = Captain::Llm::EmbeddingService.new(account_id: @account_id).get_embedding(text)
    shorten(vector)
  rescue Captain::Llm::EmbeddingService::EmbeddingsError, SocketError, SystemCallError, Faraday::Error, Timeout::Error, RubyLLM::Error => e
    # Only the class is kept: provider messages can quote what was sent.
    raise Failed, e.class.name
  end

  private

  def shorten(vector)
    dims = LabelLearning::Rules::DIMENSIONS
    cut = Array(vector).first(dims).map(&:to_f)
    norm = Math.sqrt(cut.sum { |value| value * value })
    raise Failed, 'InvalidVector' if cut.size != dims || norm.zero?

    cut.map { |value| value / norm }
  end
end

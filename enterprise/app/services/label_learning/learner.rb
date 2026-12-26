# Learns from one conversation the team has just labelled. Order matters and is the whole point:
#   1. the vector is calculated if missing (the only step that costs money),
#   2. the guess is made with the EARLIER examples of the same account, the chat itself not among them,
#   3. the guess is compared with the team's real labels and a hit or a miss is stored,
#   4. only then the chat becomes an example for the next ones.
#
# One chat is one attempt, once. If the team changes the labels later, the example takes the new labels and the stored
# attempt is judged again against them (a correction is information); no new attempt is created. If they remove every
# label the example stops teaching and its attempt stops counting until a label comes back.
class LabelLearning::Learner
  def initialize(conversation)
    @conversation = conversation
    @account = conversation.account
  end

  def call
    return unless LabelLearning::Eligibility.account?(@account)

    valid_ids = @account.labels.pluck(:id)
    LabelLearning::Cleanup.call(@account.id, valid_ids)
    label_ids = team_label_ids(valid_ids)
    example = LabelLearning::Example.find_by(conversation_id: @conversation.id)
    return update_labels(example, label_ids) if example&.learned_at
    return if label_ids.empty?

    example ||= create_example
    finalize(example, label_ids, valid_ids) if example
  end

  private

  def team_label_ids(valid_ids)
    titles = @conversation.reload.label_list.map { |title| title.to_s.downcase }
    @account.labels.where(title: titles).where(id: valid_ids).pluck(:id).sort
  end

  def update_labels(example, label_ids)
    predicted_label_id = example.predicted_label_id unless proposal_shown?
    hit = (label_ids.include?(predicted_label_id) unless predicted_label_id.nil? || label_ids.empty?)
    example.assign_attributes(label_ids: label_ids, predicted_label_id: predicted_label_id, prediction_hit: hit,
                              predicted_confidence: predicted_label_id ? example.predicted_confidence : nil)
    example.save! if example.changed?
  end

  def create_example
    account_id = @account.id
    return if LabelLearning::Eligibility.cooling_down?(account_id) || LabelLearning::Eligibility.daily_cap_reached?(account_id)
    return unless Redis::Alfred.set("label_learning:lock:#{@conversation.id}", '1', nx: true, ex: LabelLearning::Rules::LOCK_TTL.to_i)

    text = LabelLearning::ConversationText.new(@conversation).call
    return if text.blank?

    vector = embed(text)
    return unless vector

    LabelLearning::Example.create!(account_id: account_id, conversation_id: @conversation.id, embedding: vector)
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  def embed(text)
    LabelLearning::Embedder.new(@account.id).call(text)
  rescue LabelLearning::Embedder::Failed => e
    LabelLearning::Eligibility.start_cooldown(@account.id)
    Rails.logger.warn "[LabelLearning] embedding failed account=#{@account.id} error=#{e.message}"
    nil
  end

  def finalize(example, label_ids, valid_ids)
    prediction = LabelLearning::Predictor.new(account_id: @account.id, valid_label_ids: valid_ids)
                                         .call(example.embedding, exclude_id: example.id)
    # A person who was shown a proposal for this chat was influenced by it: ✓ and × are good signs of what the label
    # should be (the chat still teaches), but they are not a blind guess, so the chat is left out of the hit rate.
    prediction = nil if proposal_shown?
    example.update!(
      label_ids: label_ids, learned_at: Time.current,
      predicted_label_id: prediction&.label_id, predicted_confidence: prediction&.confidence,
      prediction_hit: prediction ? label_ids.include?(prediction.label_id) : nil
    )
  end

  def proposal_shown?
    LabelLearning::Suggestion.proposed.exists?(conversation_id: @conversation.id)
  end
end

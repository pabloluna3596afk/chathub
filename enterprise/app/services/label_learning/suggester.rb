# Proposes a label for ONE unlabelled, open chat, after the customer wrote. Never labels anything and never writes to
# the customer: it stores a proposal that the screen shows and a person confirms with ✓ (or dismisses with ×).
#
# Cost control, in the order it is checked (all of it before any money is spent):
#   - the account switch is off, or the account cannot learn            -> nothing happens
#   - the chat is closed, already has labels, was already looked at      -> nothing happens
#   - one chat in HOLDOUT_EVERY is never proposed (blind measurement)    -> nothing happens
#   - two jobs for the same chat                                         -> one pays
#   - the provider failed recently, or the daily cap is reached          -> nothing happens
# A chat is looked at once; if nothing was found it is looked at again only when the customer reaches SECOND_LOOK_AT
# messages. It is NOT recalculated on every message.
#
# The text of the chat is used for the vector and dropped; nothing of it is logged or stored.
class LabelLearning::Suggester
  def initialize(conversation)
    @conversation = conversation
    @account = conversation.account
  end

  def call
    return unless self.class.worth_looking?(@conversation)

    return unless Redis::Alfred.set("label_suggestion:lock:#{@conversation.id}", '1', nx: true, ex: LabelLearning::Rules::LOCK_TTL.to_i)

    row = reserve
    return unless row

    vector = vector_for_chat
    if vector
      store(row, vector)
    elsif row.previously_new_record?
      row.destroy!
    end
  end

  # Cheap checks, safe to run in the request path of a message (no provider, no vector).
  def self.worth_looking?(conversation)
    account = conversation.account
    account.label_suggestions_on? && conversation.open? && conversation.label_list.empty? &&
      (conversation.id % LabelLearning::Rules::HOLDOUT_EVERY) != 0 && LabelLearning::Eligibility.account?(account)
  end

  # What the message listener asks before queueing the job: worth looking and not already looked at.
  def self.work_to_do?(conversation)
    return false unless worth_looking?(conversation)

    row = LabelLearning::Suggestion.find_by(conversation_id: conversation.id)
    row.nil? || due?(row, conversation.messages.incoming.where(private: false).count)
  end

  def self.due?(row, incoming_count)
    return true if row.nil?

    row.unmatched? && row.incoming_count < LabelLearning::Rules::SECOND_LOOK_AT && incoming_count >= LabelLearning::Rules::SECOND_LOOK_AT
  end

  private

  def incoming_count
    @incoming_count ||= @conversation.messages.incoming.where(private: false).count
  end

  def daily_cap_reached?
    LabelLearning::Suggestion.where(account_id: @account.id).where(calculated_at: Time.current.beginning_of_day..).count >=
      LabelLearning::Rules::SUGGESTION_DAILY_CAP
  end

  def reserve
    @account.with_lock do
      next unless self.class.worth_looking?(@conversation.reload)
      next if LabelLearning::Eligibility.cooling_down?(@account.id) || daily_cap_reached?

      @incoming_count = nil
      row = LabelLearning::Suggestion.find_by(conversation_id: @conversation.id)
      next unless self.class.due?(row, incoming_count)

      # Count in-flight chats before paying, so two different chats cannot both take the last daily slot.
      row ||= LabelLearning::Suggestion.new(account: @account, conversation: @conversation, status: :unmatched, incoming_count: incoming_count)
      row.update!(calculated_at: Time.current)
      row
    end
  end

  def vector_for_chat
    text = LabelLearning::ConversationText.new(@conversation).call
    return if text.blank?

    LabelLearning::Embedder.new(@account.id).call(text)
  rescue LabelLearning::Embedder::Failed => e
    LabelLearning::Eligibility.start_cooldown(@account.id)
    Rails.logger.warn "[LabelLearning] suggestion embedding failed account=#{@account.id} error=#{e.message}"
    nil
  end

  def store(row, vector)
    prediction = nil
    @conversation.with_lock do
      @account.reload
      next unless self.class.worth_looking?(@conversation)

      row.lock!
      next unless row.unmatched?

      prediction = predict(vector)
      row.update!(label_id: prediction&.label_id, confidence: prediction&.confidence,
                  status: prediction ? :pending : :unmatched, incoming_count: incoming_count)
    end
    broadcast if prediction
  end

  def predict(vector)
    prediction = LabelLearning::Predictor.new(account_id: @account.id, valid_label_ids: @account.labels.pluck(:id)).call(vector)
    prediction if prediction && allowed_by_mode?(prediction.label_id)
  end

  # "Only ready" never stores (and so never shows) a label that is still studying.
  def allowed_by_mode?(label_id)
    @account.label_suggestion_mode == 'all' || LabelLearning::SuggestionPayload.ready_label_ids(@account).include?(label_id)
  end

  def broadcast
    LabelLearning::Broadcast.call(@conversation.reload)
  end
end

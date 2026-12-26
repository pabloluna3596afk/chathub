# Which accounts may learn. The customer's words reach OpenAI (the provider Captain already uses), so the rule is the
# one that lets Captain run for the account, plus a provider key and enough labels for there to be something to choose.
module LabelLearning::Eligibility
  module_function

  def account?(account)
    capable?(account) && account.labels.count >= LabelLearning::Rules::MIN_LABELS
  end

  # What the account needs before the screen makes sense (labels are explained separately on it).
  def capable?(account)
    account.feature_enabled?('captain_integration') && Llm::Config.api_key_configured?
  end

  # Only a person at the keyboard teaches. Automations, macros and assignment rules set Current.executed_by; Captain,
  # label inheritance, auto-resolve and bots run without a signed-in user.
  def team_change?
    Current.user.present? && Current.executed_by.blank?
  end

  def cooling_down?(account_id)
    Redis::Alfred.exists?(failure_key(account_id))
  end

  def start_cooldown(account_id)
    Redis::Alfred.set(failure_key(account_id), '1', ex: LabelLearning::Rules::FAILURE_COOLDOWN.to_i)
  end

  def failure_key(account_id)
    "label_learning:cooldown:#{account_id}"
  end

  def daily_cap_reached?(account_id)
    today = LabelLearning::Example.where(account_id: account_id).where(created_at: Time.current.beginning_of_day..).count
    today >= LabelLearning::Rules::DAILY_CHAT_CAP
  end
end

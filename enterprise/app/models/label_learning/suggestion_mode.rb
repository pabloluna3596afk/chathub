# The account setting behind the "Experimental" switch: off (default), only the labels that are ready, or all labels.
# Same pattern as the audio mode: a settings key, a default and a validated list of values. Only an administrator can
# change it (the account update itself is admin-only).
module LabelLearning::SuggestionMode
  extend ActiveSupport::Concern

  MODES = %w[off ready all].freeze

  included do
    store_accessor :settings, :label_suggestion_mode
    validate :label_suggestion_mode_allowed
  end

  def label_suggestion_mode
    value = settings.to_h['label_suggestion_mode']
    MODES.include?(value) ? value : 'off'
  end

  def label_suggestions_on?
    label_suggestion_mode != 'off'
  end

  private

  # Turning it on needs what the learning needs; turning it off is always possible.
  def label_suggestion_mode_allowed
    mode = settings.to_h['label_suggestion_mode']
    return if mode.blank? || mode == 'off' || mode == settings_was.to_h['label_suggestion_mode']

    errors.add(:settings, 'label_suggestion_mode is not valid') unless MODES.include?(mode)
    errors.add(:settings, 'label_suggestion_mode needs Captain and a provider') if MODES.include?(mode) && !LabelLearning::Eligibility.capable?(self)
  end
end

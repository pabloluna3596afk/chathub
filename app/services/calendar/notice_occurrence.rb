class Calendar::NoticeOccurrence
  def self.snapshot(event)
    { 'start_at' => event.start_at&.iso8601(6), 'end_at' => event.end_at&.iso8601(6),
      'revision' => movements(event).maximum(:id) }
  end

  def self.current?(message, event)
    occurrence = message.additional_attributes['calendar_occurrence']
    return occurrence == snapshot(event) if occurrence

    reminder_start = message.additional_attributes.dig('customer_reminder', 'start_at')
    return false if reminder_start && reminder_start != event.start_at&.iso8601(6)

    # Legacy notices have no revision: a later movement makes their buttons and copy obsolete, including A -> B -> A.
    !movements(event).exists?(created_at: message.created_at..)
  end

  def self.movements(event)
    event.activities.where(action: %w[updated moved_in_google]).where("details ?| array['start_at', 'end_at']")
  end
  private_class_method :movements
end

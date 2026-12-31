module Enterprise::Message
  include Concerns::CaptainMessageAvailability

  COMPLETION_CANCEL_CAUSES = { 'incoming' => 'new_incoming', 'outgoing' => 'human_reply' }.freeze

  CALL_PAYLOAD_PRELOADS = { call: [:contact, :accepted_by_agent, { inbox: :channel, recording_attachment: :blob }] }.freeze

  module ClassMethods
    def preload_payload(messages, available_records: [])
      super
      decision_ids = Captain::Decision.where(anchor_message_id: messages.map(&:id)).distinct.pluck(:anchor_message_id).to_set
      messages.each { |message| message.captain_decision_available = decision_ids.include?(message.id) }
      ActiveRecord::Associations::Preloader.new(
        records: messages.select(&:voice_call?), associations: CALL_PAYLOAD_PRELOADS, available_records: available_records
      ).call
    end
  end

  def self.prepended(base)
    base.singleton_class.prepend(ClassMethods)
    base.class_eval do
      after_create :cancel_captain_completion_signal
      after_update_commit -> { ::Captain::Conversation::DeliveryFailureJob.perform_later(id) },
                          if: -> { saved_change_to_status? && failed? && ::Captain::Conversation::DeliveryFailureJob.counts?(self) }
      has_many :captain_decisions, class_name: 'Captain::Decision', foreign_key: :anchor_message_id, dependent: :nullify, inverse_of: :anchor_message

      has_one :call, class_name: 'Call', foreign_key: :message_id, dependent: :nullify, inverse_of: :message

      # Scheduling and freshness checks must share this scope so an email auto reply cannot cancel a pending response.
      scope :captain_response_triggering, lambda {
        incoming.joins(:inbox).where(
          "((messages.content_attributes #>> '{}')::jsonb -> 'email' ->> 'auto_reply') IS DISTINCT FROM 'true' OR " \
          "(messages.content_type != :incoming_email AND inboxes.channel_type != 'Channel::Email')",
          incoming_email: content_types[:incoming_email]
        )
      }
    end
  end

  def push_event_data(**)
    data = super.except(:captain_turn_result)
    data[:call] = call.push_event_data if content_type == 'voice_call' && call.present?
    data
  end

  def captain_response_triggering?
    return incoming? && !auto_reply_email? unless persisted?

    self.class.captain_response_triggering.exists?(id: id)
  end

  private

  def cancel_captain_completion_signal
    return unless incoming? || (outgoing? && !private? && sender_type == 'User')
    return unless conversation.additional_attributes.keys.intersect?(%w[captain_completion captain_loop_guard])

    conversation.with_lock do
      cause = COMPLETION_CANCEL_CAUSES.fetch(message_type)
      ::Captain::Conversation::CompletionSignal.cancel(conversation, cause: cause)
      conversation.save! if conversation.changed?
    end
  end

  def reopen_resolved_conversation
    assistant = conversation.inbox.captain_assistant

    return super if assistant.blank? || conversation.inbox.external_bot_active?

    conversation.captain_control_event = 'reopen'
    result = assistant.engagement_result(conversation.contact, conversation)
    if result[:engages]
      super
      own_reopened_conversation(assistant)
    else
      reopen_without_captain(assistant, result)
    end
    ::Captain::Decisions::ControlRecording.new(conversation, assistant).record('reopen', id, trigger: 'customer_message', anchor: self)
  ensure
    conversation.captain_control_event = nil
  end

  def reopen_without_captain(assistant, result)
    conversation.record_captain_skip(assistant, result)
    ContactOwners::RoutingService.new(conversation).incoming
    conversation.open!
  end

  # A resolved conversation that the customer reopens for Captain is handed to the assistant: any person who was
  # assigned is cleared and the assistant becomes the owner, as in a brand new conversation. If a person replies
  # afterwards they take it back (see #mark_pending_conversation_as_open_for_human_response). Nothing changes when
  # the assistant already owns it. The team is left untouched.
  def own_reopened_conversation(assistant)
    return unless conversation.pending?
    return if conversation.ai_assignee == assistant && conversation.assignee_id.blank?

    attributes = conversation.additional_attributes.merge('captain_reopened_at' => Time.current.iso8601)
    attributes['captain_previous_assignee_id'] = conversation.assignee_id if conversation.assignee_id
    conversation.update!(assignee_id: nil, ai_assignee: assistant, additional_attributes: attributes)
  end

  def mark_pending_conversation_as_open_for_human_response
    return unless captain_human_takeover?

    author = sender
    ::Captain::Decisions::ControlRecording.with_human_context(self) do
      # An agent's reply takes the conversation: Captain's ownership is cleared and the agent becomes the assignee,
      # which also clears the escalation mark.
      conversation.ai_assignee = nil if conversation.ai_assignee_type == 'Captain::Assistant'
      conversation.assignee = author if author.is_a?(User) && conversation.assignee_id.blank?
      conversation.open!
      return ::Captain::Decisions::ControlRecording.open_human_reply(self) unless conversation.saved_change_to_status?

      create_captain_auto_open_activity_message
    end
  end

  def captain_human_takeover?
    (captain_pending_conversation? || captain_escalated_conversation?) &&
      human_response? && captain_takeover_author? && !bot_response? && !private? && !template_bootstrap_message?
  end

  # A person takes the conversation from Captain: an agent (their macros included), the channel's own app or Slack.
  # A running Flow does too, or both would answer the customer. Automations and system messages do not.
  def captain_takeover_author?
    return false if content_attributes['automation_rule_id'].present?

    sender.is_a?(User) || content_attributes['external_echo'].present? || external_source_id_slack.present? || conversation.in_flow?
  end

  def captain_pending_conversation?
    return false unless conversation.pending?

    ::CaptainInbox.exists?(inbox_id: conversation.inbox_id)
  end

  def captain_escalated_conversation?
    conversation.captain_escalated?
  end

  def template_bootstrap_message?
    additional_attributes['template_params'].present? &&
      !conversation.messages.incoming.exists?
  end

  def create_captain_auto_open_activity_message
    ::Captain::Decisions::ControlRecording.human_activity(self)
  end
end

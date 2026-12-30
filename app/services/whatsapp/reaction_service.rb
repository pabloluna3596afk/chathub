class Whatsapp::ReactionService
  MAX_MESSAGE_AGE = 30.days
  ATTRIBUTE = 'whatsapp_reactions'.freeze
  EVENT_IDS_ATTRIBUTE = 'whatsapp_reaction_event_ids'.freeze
  MAX_EVENT_IDS = 128

  def self.unavailable_reason(message)
    conversation = message.conversation
    return :unsupported_provider unless message.inbox.channel_type == 'Channel::Whatsapp'
    return :unavailable_message unless reactable_message?(message)
    return :outside_messaging_window unless conversation.can_reply?
    return :bot_owned if conversation.pending? && conversation.assignee_agent_bot_id.present?
  end

  def self.reactable_message?(message)
    message.incoming? && !message.private? && message.source_id.present? &&
      [message.deleted, message.failed?, message.content_attributes['is_unsupported']].none? &&
      message.created_at > MAX_MESSAGE_AGE.ago
  end
  private_class_method :reactable_message?

  def initialize(message)
    @message = message
  end

  def receive(payload, outgoing_echo: false)
    participant = outgoing_echo ? 'business' : 'contact'
    reaction = {
      'emoji' => payload.dig(:reaction, :emoji) || '',
      'timestamp' => payload.fetch(:timestamp).to_i,
      'event_id' => payload.fetch(:id)
    }
    change(participant, event_id: reaction['event_id']) do |current|
      next if @message.deleted

      next if reaction['timestamp'] < current.fetch('timestamp', 0)

      reaction
    end
  end

  def send_reaction(emoji, user)
    change('business') do |current|
      reason = self.class.unavailable_reason(@message)
      raise CustomExceptions::WhatsappReactionError, I18n.t("errors.whatsapp_reactions.#{reason}") if reason

      emoji = '' if emoji == current['emoji']
      channel = @message.inbox.channel
      source_id = channel.provider_service.send_reaction(@message.conversation.contact_inbox.source_id, @message.source_id, emoji)
      {
        'emoji' => emoji, 'timestamp' => Time.current.to_f,
        'user_id' => user.id, 'user_name' => user.name, 'source_id' => source_id,
        'previous' => current.except('previous')
      }
    end
  end

  def process_status(status)
    change('business') do |current|
      next if @message.deleted
      next unless current['source_id'] == status[:id]

      if status[:status] == 'failed'
        current.fetch('previous', {}).merge('failed' => true)
      elsif status[:pricing].present?
        pricing = status[:pricing].slice(:billable, :pricing_model, :type, :category).stringify_keys
        current.merge('pricing' => pricing.merge('status' => status[:status], 'at' => status[:timestamp].to_i))
      end
    end
  end

  private

  def change(participant, event_id: nil)
    changed = @message.with_lock do
      reactions = @message.content_attributes.fetch(ATTRIBUTE, {})
      current = reactions.fetch(participant, {})
      event_history = @message.content_attributes.fetch(EVENT_IDS_ATTRIBUTE, {})
      event_ids = event_history.fetch(participant, [current['event_id']].compact)
      next false if event_id && event_ids.include?(event_id)

      replacement = yield current
      next false unless replacement

      applied_ids = (event_ids + [event_id]).last(MAX_EVENT_IDS) if event_id
      persist_reaction(participant, replacement, event_ids: applied_ids)
      true
    end
    return unless changed

    Rails.configuration.dispatcher.dispatch(Events::Types::MESSAGE_REACTION_UPDATED, Time.current, message: @message.reload)
    @message
  end

  def persist_reaction(participant, replacement, event_ids: nil)
    attributes = @message.content_attributes.merge(
      ATTRIBUTE => @message.content_attributes.fetch(ATTRIBUTE, {}).merge(participant => replacement),
      'whatsapp_reaction_version' => Time.current.to_f
    )
    if event_ids
      history = @message.content_attributes.fetch(EVENT_IDS_ATTRIBUTE, {})
      attributes[EVENT_IDS_ATTRIBUTE] = history.merge(participant => event_ids)
    end
    # Reactions must bypass message callbacks: no reopening, unread counts, AI, hooks or reporting.
    @message.update_columns(content_attributes: attributes) # rubocop:disable Rails/SkipsModelValidations
    index_contact_reaction(replacement) if participant == 'contact'
  end

  def index_contact_reaction(reaction)
    conversation = @message.conversation
    conversation.with_lock do
      pointer = Conversations::WhatsappReactionPreview::POINTER
      previous_id = conversation.additional_attributes[pointer]
      previous = conversation.messages.find_by(id: previous_id) if previous_id
      previous_timestamp = previous&.content_attributes&.dig(ATTRIBUTE, 'contact', 'timestamp') || 0
      next if previous_timestamp > reaction['timestamp']

      # The conversation caches only a pointer; the message owns the emoji and timestamp.
      attributes = conversation.additional_attributes.merge(pointer => @message.id)
      conversation.update_columns(additional_attributes: attributes) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end

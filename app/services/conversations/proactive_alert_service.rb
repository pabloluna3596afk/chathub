class Conversations::ProactiveAlertService
  RECEIPTS_KEY = 'proactive_alert_receipts'.freeze

  def initialize(conversation, settings:, now:)
    @conversation = conversation
    @settings = settings
    @now = now
  end

  def perform
    @conversation.with_lock do
      return unless eligible?

      @incoming = @conversation.messages.incoming.where(private: false).last
      return unless @incoming

      @episode = @conversation.waiting_since.utc.iso8601(6)
      @receipts = @conversation.additional_attributes.fetch(RECEIPTS_KEY, {}).dup
      notify_window_closing
      notify_unanswered
      return unless @receipts_changed

      # Internal receipts must not trigger conversation-update automations.
      @conversation.update_column(:additional_attributes, @conversation.additional_attributes.merge(RECEIPTS_KEY => @receipts)) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  private

  def eligible?
    @conversation.open? && @conversation.waiting_since && @conversation.assignee_agent_bot_id.nil? &&
      !@conversation.inbox.out_of_office? && !@conversation.contact.blocked?
  end

  def notify_window_closing
    channel = @conversation.inbox.channel
    return unless channel.is_a?(Channel::Whatsapp) || (channel.is_a?(Channel::TwilioSms) && channel.medium == 'whatsapp')

    expires_at = Conversations::MessageWindowService.new(@conversation, last_incoming_message: @incoming).expires_at
    return unless expires_at && @now < expires_at && expires_at <= @now + @settings['whatsapp_window_minutes'].minutes

    notify_once('whatsapp_window_closing', "#{@episode}:#{@incoming.id}", recipients, 'window', expires_at: expires_at.to_i)
  end

  def notify_unanswered
    return unless @conversation.waiting_since <= @now - @settings['unanswered_hours'].hours

    notify_once('conversation_unanswered', @episode, recipients, 'unanswered', level: 1)
    return unless @settings['escalate'] && @conversation.waiting_since <= @now - (2 * @settings['unanswered_hours']).hours

    admins = @conversation.account.users.where(account_users: { role: AccountUser.roles.fetch('administrator') })
    notify_once('conversation_unanswered', @episode, admins, 'escalated', level: 2)
  end

  def recipients
    return @conversation.account.users.where(id: @conversation.assignee_id) if @conversation.assignee_id

    @conversation.inbox.members
  end

  def notify_once(type, episode, users, key, **meta)
    return if @receipts[key] == episode

    delivered = users.filter_map do |user|
      NotificationBuilder.new(notification_type: type, account: @conversation.account, user: user,
                              primary_actor: @conversation, meta: meta.merge(hours: @settings['unanswered_hours'])).perform
    end
    return if delivered.empty?

    @receipts[key] = episode
    @receipts_changed = true
  end
end

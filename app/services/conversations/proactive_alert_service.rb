class Conversations::ProactiveAlertService
  RECEIPTS_KEY = 'proactive_alert_receipts'.freeze

  def initialize(conversation)
    @conversation = conversation
  end

  def perform
    @conversation.with_lock do
      @now = Time.current
      @inbox = @conversation.inbox
      @settings = @inbox.proactive_alert_settings
      return unless eligible?

      @incoming = @conversation.messages.incoming.where(private: false).last
      return unless @incoming

      @waiting_from = waiting_from(@inbox.proactive_alert_active_since('enabled'))
      return unless @waiting_from

      @episode = @waiting_from.utc.iso8601(6)
      @receipts = @conversation.additional_attributes.fetch(RECEIPTS_KEY, {}).dup
      notify_unanswered
      # Only the latest notification of a conversation is kept, so the one with a deadline goes last.
      notify_window_closing
      return unless @receipts_changed

      # Internal receipts must not trigger conversation-update automations.
      @conversation.update_column(:additional_attributes, @conversation.additional_attributes.merge(RECEIPTS_KEY => @receipts)) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  private

  def eligible?
    @settings['enabled'] && @conversation.open? && @conversation.waiting_since && @conversation.assignee_agent_bot_id.nil? &&
      !@inbox.out_of_office? && !@conversation.contact.blocked?
  end

  # A wait that began before the alert was switched on only counts from the customer's next message.
  def waiting_from(active_since)
    waiting_since = @conversation.waiting_since
    return waiting_since if active_since.nil? || waiting_since >= active_since

    @conversation.messages.incoming.where(private: false, created_at: active_since..).minimum(:created_at)
  end

  def notify_window_closing
    return unless @inbox.proactive_alert_whatsapp?

    expires_at = Conversations::MessageWindowService.new(@conversation, last_incoming_message: @incoming).expires_at
    return unless expires_at && @now < expires_at && expires_at <= @now + @settings['whatsapp_window_minutes'].minutes

    notify_once('whatsapp_window_closing', "#{@episode}:#{@incoming.id}", recipients, 'window', expires_at: expires_at.to_i)
  end

  def notify_unanswered
    return unless @waiting_from <= @now - @settings['unanswered_minutes'].minutes

    notify_once('conversation_unanswered', @episode, recipients, 'unanswered', level: 1)
    return unless @settings['escalate'] && escalation_due?

    admins = @conversation.account.users.where(account_users: { role: AccountUser.roles.fetch('administrator') })
    notify_once('conversation_unanswered', @episode, admins, 'escalated', level: 2)
  end

  def escalation_due?
    from = waiting_from(@inbox.proactive_alert_active_since('escalate'))
    from.present? && from <= @now - (2 * @settings['unanswered_minutes']).minutes
  end

  def recipients
    return @conversation.account.users.where(id: @conversation.assignee_id) if @conversation.assignee_id

    @inbox.members
  end

  def notify_once(type, episode, users, key, **meta)
    return if @receipts[key] == episode

    delivered = users.filter_map do |user|
      NotificationBuilder.new(notification_type: type, account: @conversation.account, user: user,
                              primary_actor: @conversation,
                              meta: meta.merge(waiting_minutes: ((@now - @waiting_from) / 60).floor)).perform
    end
    return if delivered.empty?

    @receipts[key] = episode
    @receipts_changed = true
  end
end

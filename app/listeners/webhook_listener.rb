class WebhookListener < BaseListener
  def conversation_status_changed(event)
    conversation = extract_conversation_and_account(event)[0]
    changed_attributes = extract_changed_attributes(event)
    deliver_webhook_payloads(conversation.inbox, __method__.to_s) do
      conversation.webhook_data.merge(event: __method__.to_s, changed_attributes: changed_attributes)
    end
  end

  def conversation_updated(event)
    conversation = extract_conversation_and_account(event)[0]
    changed_attributes = extract_changed_attributes(event)
    deliver_webhook_payloads(conversation.inbox, __method__.to_s) do
      conversation.webhook_data.merge(event: __method__.to_s, changed_attributes: changed_attributes)
    end
  end

  def conversation_created(event)
    conversation = extract_conversation_and_account(event)[0]
    deliver_webhook_payloads(conversation.inbox, __method__.to_s) { conversation.webhook_data.merge(event: __method__.to_s) }
  end

  def message_created(event)
    message = extract_message_and_account(event)[0]

    return unless message.webhook_sendable?

    deliver_webhook_payloads(message.inbox, __method__.to_s) { message.webhook_data.merge(event: __method__.to_s) }
  end

  def message_updated(event)
    message = extract_message_and_account(event)[0]

    return unless message.webhook_sendable?

    deliver_webhook_payloads(message.inbox, __method__.to_s) { message.webhook_data.merge(event: __method__.to_s) }
  end

  def webwidget_triggered(event)
    contact_inbox = event.data[:contact_inbox]

    deliver_webhook_payloads(contact_inbox.inbox, __method__.to_s) do
      contact_inbox.webhook_data.merge(event: __method__.to_s).tap { |payload| payload[:event_info] = event.data[:event_info] }
    end
  end

  def contact_created(event)
    contact, account = extract_contact_and_account(event)
    deliver_account_webhooks(account, __method__.to_s) { contact.webhook_data.merge(event: __method__.to_s) }
  end

  def contact_updated(event)
    contact, account = extract_contact_and_account(event)
    changed_attributes = extract_changed_attributes(event)
    return if changed_attributes.blank?

    deliver_account_webhooks(account, __method__.to_s) do
      contact.webhook_data.merge(event: __method__.to_s, changed_attributes: changed_attributes)
    end
  end

  def inbox_created(event)
    inbox, account = extract_inbox_and_account(event)
    deliver_account_webhooks(account, __method__.to_s) { Inbox::EventDataPresenter.new(inbox).webhook_data.merge(event: __method__.to_s) }
  end

  def inbox_updated(event)
    inbox, account = extract_inbox_and_account(event)
    changed_attributes = extract_changed_attributes(event)
    return if changed_attributes.blank?

    deliver_account_webhooks(account, __method__.to_s) do
      Inbox::EventDataPresenter.new(inbox).webhook_data.merge(event: __method__.to_s, changed_attributes: changed_attributes)
    end
  end

  def article_created(event)
    deliver_article_webhook(event)
  end

  def article_updated(event)
    return if event.data[:changed_attributes].blank?

    deliver_article_webhook(event, changed_attributes: extract_changed_attributes(event))
  end

  def article_deleted(event)
    deliver_article_webhook(event)
  end

  def conversation_typing_on(event)
    handle_typing_status(__method__.to_s, event)
  end

  def conversation_typing_off(event)
    handle_typing_status(__method__.to_s, event)
  end

  private

  def deliver_article_webhook(event, **attributes)
    article_data = event.data[:article_data]
    account = Account.find_by(id: article_data.dig(:account, :id))
    return if account.nil?

    deliver_account_webhooks(account, event.method_name.to_s) { article_data.merge(event: event.method_name.to_s, **attributes) }
  end

  def handle_typing_status(event_name, event)
    conversation = event.data[:conversation]
    user = event.data[:user]

    deliver_webhook_payloads(conversation.inbox, event_name) do
      {
        event: event_name,
        user: user.webhook_data,
        conversation: conversation.webhook_data,
        is_private: event.data[:is_private] || false
      }
    end
  end

  # The payload (a full serialization of the record) is only built when someone will receive it: an account webhook that
  # subscribes to the event, or the API inbox webhook. The block returns the payload.
  def deliver_account_webhooks(account, event_name)
    webhooks = subscribed_account_webhooks(account, event_name)
    return if webhooks.empty?

    payload = yield
    send_account_webhooks(webhooks, payload)
  end

  def deliver_api_inbox_webhooks(payload, inbox)
    return unless api_inbox_webhook?(inbox)

    WebhookJob.perform_later(inbox.channel.webhook_url, payload, :api_inbox_webhook,
                             secret: inbox.channel.secret, delivery_id: SecureRandom.uuid)
  end

  def deliver_webhook_payloads(inbox, event_name)
    webhooks = subscribed_account_webhooks(inbox.account, event_name)
    return if webhooks.empty? && !api_inbox_webhook?(inbox)

    payload = yield
    send_account_webhooks(webhooks, payload)
    deliver_api_inbox_webhooks(payload, inbox)
  end

  def subscribed_account_webhooks(account, event_name)
    return [] unless account.api_and_webhooks_enabled?

    account.webhooks.account_type.select { |webhook| webhook.subscriptions.include?(event_name) }
  end

  def send_account_webhooks(webhooks, payload)
    webhooks.each do |webhook|
      WebhookJob.perform_later(webhook.url, payload, :account_webhook,
                               secret: webhook.secret,
                               delivery_id: SecureRandom.uuid)
    end
  end

  def api_inbox_webhook?(inbox)
    inbox.channel_type == 'Channel::Api' && inbox.channel.webhook_url.present?
  end
end

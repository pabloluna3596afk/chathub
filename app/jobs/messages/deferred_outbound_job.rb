class Messages::DeferredOutboundJob < ApplicationJob
  queue_as :high

  MESSAGE_JOB_ID_KEY = 'deferred_outbound_job_id'.freeze

  def perform(conversation_id:, content: nil, blob_ids: nil, user_id: nil, message_source_attrs: nil)
    conversation = Conversation.find_by(id: conversation_id)
    return if conversation.blank?

    conversation.with_lock do
      next if conversation.messages.exists?(['additional_attributes ->> ? = ?', MESSAGE_JOB_ID_KEY, job_id])

      deliver_message(conversation, content: content, blob_ids: blob_ids, user_id: user_id, message_source_attrs: message_source_attrs)
    end
  end

  private

  def deliver_message(conversation, content:, blob_ids:, user_id:, message_source_attrs:)
    user = User.find_by(id: user_id) if user_id.present?
    return if user_id.present? && !sender_authorized?(conversation, user)

    unless conversation.can_reply?
      leave_messaging_window_note(conversation, message_source_attrs)
      return
    end

    if blob_ids.present?
      send_attachment(conversation, user, Array(blob_ids), message_source_attrs, content)
    else
      send_text(conversation, user, content, message_source_attrs)
    end
  end

  def sender_authorized?(conversation, user)
    return false unless user

    account = conversation.account
    membership = account.account_users.find_by(user_id: user.id)
    return false unless membership

    ConversationPolicy.new({ user: user, account: account, account_user: membership }, conversation).show?
  end

  def leave_messaging_window_note(conversation, message_source_attrs)
    attrs = (message_source_attrs || {}).with_indifferent_access
    rule_id = attrs[:automation_rule_id]
    rule = AutomationRule.find_by(id: rule_id) if rule_id.present?
    account = conversation.account
    locale = account.locale.presence || I18n.default_locale
    name = rule&.name.presence || attrs.dig(:message_source, :name).presence ||
           I18n.t('automation.system_name', locale: locale)
    content = I18n.with_locale(locale) do
      I18n.t('automation.message_skipped_messaging_window', name: name)
    end

    note_attrs = { messaging_window_skipped: true }
    note_attrs.merge!(attrs.slice(:message_source, :automation_rule_id, :automation_rule_name))

    Conversations::SystemAuditNote.perform(
      conversation: conversation,
      content: content,
      content_attributes: note_attrs
    )
  end

  def send_text(conversation, user, content, message_source_attrs)
    return if content.blank?

    params = { content: content, private: false }
    params[:content_attributes] = message_source_attrs if message_source_attrs.present?

    build_message(conversation, user, params)
  end

  def send_attachment(conversation, user, blob_ids, message_source_attrs, content)
    blobs = ActiveStorage::Blob.where(id: blob_ids).in_order_of(:id, blob_ids)
    return if blobs.blank?

    helper = ActionService.new(conversation)
    params = helper.attachment_message_params(blobs).merge(content: content)
    params[:content_attributes] = message_source_attrs if message_source_attrs.present?

    build_message(conversation, user, params)
  end

  def build_message(conversation, user, params)
    Messages::MessageBuilder.new(user, conversation, params).perform do |message|
      message.additional_attributes[MESSAGE_JOB_ID_KEY] = job_id
    end
  end
end

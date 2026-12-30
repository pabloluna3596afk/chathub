class ActionCableBroadcastJob < ApplicationJob
  queue_as :critical
  self.log_arguments = false
  include Events::Types
  include ActionCableContactBroadcast

  CONVERSATION_UPDATE_EVENTS = [
    CONVERSATION_READ,
    CONVERSATION_UPDATED,
    TEAM_CHANGED,
    ASSIGNEE_CHANGED,
    CONVERSATION_STATUS_CHANGED
  ].freeze

  # widget_members are web widget sessions. They get widget_data, or the widget payload of a refreshed conversation.
  def perform(members, event_name, data, widget_members: [], widget_data: nil, public_contact_payload: false) # rubocop:disable Metrics/ParameterLists
    return if members.blank? && widget_members.blank?
    return unless notification_recipient_authorized?(event_name, data)

    members = authorized_members(members, event_name, data)
    conversation = latest_conversation(event_name, data)
    broadcast_data = refreshed_data(conversation, event_name, data)
    broadcast_data = public_conversation_data(conversation, broadcast_data) if conversation && public_contact_payload
    broadcast_to_members(members, event_name, broadcast_data)
    broadcast_to_members(widget_members, event_name, conversation ? refreshed_widget_data(conversation, data) : widget_data)
  end

  private

  def authorized_members(members, event_name, data)
    return members unless event_name == CONVERSATION_MENTIONED

    conversation = Conversation.find_by(account_id: data[:account_id], display_id: data[:id])
    return [] unless conversation

    User.where(pubsub_token: members).select do |user|
      Notification.recipient_authorized?(conversation: conversation, user: user)
    end.map(&:pubsub_token)
  end

  def notification_recipient_authorized?(event_name, data)
    return true unless [NOTIFICATION_CREATED, NOTIFICATION_UPDATED].include?(event_name)

    Notification.find_by(id: data.dig(:notification, :id))&.recipient_authorized?
  end

  # Ensures that only the latest available data is sent to prevent UI issues
  # caused by out-of-order events during high-traffic periods. This prevents
  # the conversation job from processing outdated data.
  def latest_conversation(event_name, data)
    return unless CONVERSATION_UPDATE_EVENTS.include?(event_name)

    Account.find(data[:account_id]).conversations.find_by!(display_id: data[:id])
  end

  def refreshed_data(conversation, event_name, data)
    return data unless conversation

    broadcast_data = conversation.push_event_data.merge(account_id: data[:account_id])
    if event_name == ASSIGNEE_CHANGED
      # Keep the original assignment together even when the conversation is
      # refreshed. The dashboard checks its identity against the current owner.
      # Other events omit this field so unrelated updates cannot overwrite it.
      broadcast_data[:assignment] = {
        automatic: data[:automatic_assignment] == true,
        assignee_id: data.dig(:meta, :assignee, :id),
        assignee_type: data.dig(:meta, :assignee_type),
        updated_at: data[:updated_at]
      }
    end
    broadcast_data
  end

  def refreshed_widget_data(conversation, data)
    conversation.widget_push_event_data.merge(account_id: data[:account_id])
  end

  def broadcast_to_members(members, event_name, broadcast_data)
    members.each do |member|
      ActionCable.server.broadcast(
        member,
        {
          event: event_name,
          data: broadcast_data
        }
      )
    end
  end
end

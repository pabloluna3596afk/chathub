class Calendar::ExternalNotices::Incoming
  PREFIX = 'calendar-external:'.freeze

  def initialize(inbox:, message:)
    @inbox = inbox
    @message = message.with_indifferent_access
  end

  # True only when the message belongs to the notices (an own button, a recognised answer to a notice or the word
  # "agenda" while notices are on). Everything else follows the normal path and reaches the team.
  def perform
    payload = @message.dig(:interactive, :button_reply, :id) || @message.dig(:button, :payload)
    notice = notice_for(payload)
    resource = notice&.calendar_resource || registered_resource
    captured = resource ? process(resource, notice, payload) : false
    payload.to_s.start_with?(PREFIX) || captured
  end

  private

  def process(resource, notice, payload)
    return false unless resource.phone_number == sender && resource.external_inbox_id == @inbox.id
    return false unless Calendar::ExternalNotices::Scheduler.eligible?(resource)

    resource.with_lock { update_window(resource) }
    return answer(notice, payload) if notice
    return false unless @message.dig(:text, :body).to_s.strip.casecmp?('agenda')

    Calendar::ExternalNotices::Scheduler.agenda(resource, key: "request:#{@message.fetch(:id)}", requested: true)
    true
  end

  def sender
    value = @message[:from].to_s
    "+#{value}" if value.match?(/\A[1-9]\d{6,14}\z/)
  end

  def registered_resource
    return unless sender

    @inbox.account.calendar_resources.where(external_inbox_id: @inbox.id, phone_number: sender, kind: 'external')
          .order(external_notices_enabled: :desc, id: :asc).first
  end

  def notice_for(payload)
    scope = CalendarExternalNotice.where(inbox_id: @inbox.id, recipient: sender)
    if payload.to_s.start_with?(PREFIX)
      token = payload.split(':')[1]
      return scope.find_by(reply_token: token)
    end
    reference = @message.dig(:context, :id)
    scope.find_by(source_id: reference) if reference.present?
  end

  def update_window(resource)
    timestamp = @message[:timestamp].to_s
    return unless timestamp.match?(/\A\d{10}\z/)

    received = [Time.zone.at(timestamp.to_i), Time.current].min
    resource.update!(external_last_incoming_at: received) if !resource.external_last_incoming_at || received > resource.external_last_incoming_at
  end

  def action_for(notice, payload)
    actions = Calendar::ExternalNotices::Templates.actions(notice.kind)
    return actions.find { |action| payload == "#{PREFIX}#{notice.reply_token}:#{action}" } if payload.to_s.start_with?(PREFIX)

    label = @message.dig(:button, :text) || @message.dig(:interactive, :button_reply, :title)
    actions.find { |action| Calendar::ExternalNotices::Templates.text(action, @inbox.account) == label }
  end

  def answer(notice, payload)
    action = action_for(notice, payload)
    return false unless action

    if action == 'view'
      Calendar::ExternalNotices::Scheduler.agenda(notice.calendar_resource, key: "request:#{@message.fetch(:id)}", requested: true)
    else
      record_answer(notice, action)
    end
    true
  end

  def record_answer(notice, action)
    notice.calendar_event.with_lock do
      notice.reload
      next unless notice.current? && notice.calendar_event.start_at > Time.current
      next if notice.answer == action

      notify_team(notice) if action == 'decline'
      notice.update!(answer: action, answered_at: Time.current)
    end
  end

  def notify_team(notice)
    event = notice.calendar_event
    event.activities.create!(account: event.account, action: 'updated', details: { 'external_response' => 'decline' })
    conversation = event.conversation
    return unless conversation

    conversation.messages.create!(account_id: event.account_id, inbox_id: conversation.inbox_id,
                                  message_type: :outgoing, private: true,
                                  content: team_note_content(notice, conversation))
  end

  def team_note_content(notice, conversation)
    recipients = conversation.assignee ? [conversation.assignee] : conversation.inbox.members
    mentions = recipients.map do |user|
      name = URI::DEFAULT_PARSER.escape(user.name, /[^A-Za-z0-9\-_.!~*'()]/)
      "[@#{user.name}](mention://user/#{user.id}/#{name})"
    end
    text = Calendar::ExternalNotices::Templates.text('declined_note', notice.calendar_resource.account,
                                                     **notice.snapshot.fetch('values').symbolize_keys)
    [mentions.join(' '), text].reject(&:blank?).join("\n\n")
  end
end

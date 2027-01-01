# These examples are about what booking and moving do once the customer agreed (reminders, recovery, invitations...), not about the
# lock that decides whether they agreed: that one has its own spec (appointment_confirmation_lock_spec.rb). So every confirmed call
# here starts from a proposal the customer already accepted, exactly like a customer who said yes and only had a detail missing.
module CustomerAgreedToTheTime
  class << self
    attr_accessor :enabled
  end

  def perform(tool_context, **args)
    agree_before(tool_context, args) if CustomerAgreedToTheTime.enabled && args[:customer_confirmed].to_s == 'true'
    super
  end

  private

  def agree_before(tool_context, args)
    conversation = Conversation.find(tool_context.state[:conversation][:id])
    value = (args[:start] || args[:new_start]).to_s
    if value.match?(Captain::Tools::BaseAppointmentTool::ISO_START)
      accept_time(conversation, tool_context, value, args)
    elsif Captain::QuickReplies.choice(conversation, value)&.key?('contact_id')
      tap_button(conversation, value)
    end
  rescue ArgumentError
    nil
  end

  def accept_time(conversation, tool_context, value, args)
    kind = is_a?(Captain::Tools::RescheduleAppointmentTool) ? 'reschedule' : 'book'
    event_id = (resolve_event_id(conversation, args[:event_id]) if kind == 'reschedule')
    Captain::AppointmentProposal.accept(conversation, { start_at: Time.iso8601(value), event_id: event_id,
                                                        selection: args.slice(*Captain::AppointmentSelection::KEYS) },
                                        kind: kind, message_id: tool_context.state[:responding_to_message_id])
  end

  # The customer tapped the button: their message is its text.
  def tap_button(conversation, value)
    return if conversation.messages.incoming.order(:id).last&.content == value

    conversation.messages.create!(message_type: :incoming, content: value, account: conversation.account, inbox: conversation.inbox,
                                  sender: conversation.contact)
  end
end
Captain::Tools::BookAppointmentTool.prepend(CustomerAgreedToTheTime)
Captain::Tools::RescheduleAppointmentTool.prepend(CustomerAgreedToTheTime)

RSpec.configure do |config|
  config.before(:each, :customer_agreed) { CustomerAgreedToTheTime.enabled = true }
  config.after(:each, :customer_agreed) { CustomerAgreedToTheTime.enabled = false }
end

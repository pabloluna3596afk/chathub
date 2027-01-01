class MessageTemplates::Template::OutOfOffice
  pattr_initialize [:conversation!, :prefix]

  def self.perform_if_applicable(conversation, prefix: nil)
    inbox = conversation.inbox
    return unless inbox.out_of_office?
    return if inbox.out_of_office_message.blank?

    new(conversation: conversation, prefix: prefix).perform
  end

  def perform
    ActiveRecord::Base.transaction do
      # A prefix is generated text: only the written message is resolved, and it was resolved above.
      conversation.messages.create!(out_of_office_message_params) { |message| message.variables_resolved! if prefix.present? }
    end
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
    true
  end

  private

  delegate :contact, :account, to: :conversation
  delegate :inbox, to: :message

  def out_of_office_message_params
    content = @conversation.inbox&.out_of_office_message

    {
      account_id: @conversation.account_id,
      inbox_id: @conversation.inbox_id,
      message_type: :template,
      content: prefix.present? ? "#{prefix}\n\n#{resolved(content)}" : content
    }
  end

  def resolved(content)
    template = Message.new(conversation: conversation, message_type: :template, content: content,
                           account_id: conversation.account_id, inbox_id: conversation.inbox_id)
    Variables::Resolver.new(drops: Variables::ContextFactory.for_message(template)).render(content, protect_code: true)
  rescue Liquid::Error
    content
  end
end

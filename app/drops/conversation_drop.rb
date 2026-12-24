class ConversationDrop < BaseDrop
  include MessageFormatHelper

  def initialize(conversation, template: false)
    super(conversation)
    @template = template
  end

  def with_template_name_fallback
    self.class.new(@obj, template: true)
  end

  def name_unavailable?
    !Contacts::NamePresenter.usable?(@obj.contact.name)
  end

  def name_missing?
    @obj.contact.name.blank?
  end

  def name_fallback
    ContactDrop.new(@obj.contact, template: @template).name_fallback
  end

  def id
    @obj.try(:display_id)
  end

  def display_id
    @obj.try(:display_id)
  end

  def contact_name
    return 'Customer' if @obj.contact.name.nil?
    return @obj.contact.name.capitalize if Contacts::NamePresenter.usable?(@obj.contact.name)

    ContactDrop.new(@obj.contact, template: @template).name
  end

  def recent_messages
    @obj.try(:recent_messages).map do |message|
      {
        'sender' => message_sender_name(message.sender),
        'content' => render_notification_content(message.content),
        'attachments' => message.attachments.map(&:file_url)
      }
    end
  end

  def custom_attribute
    custom_attributes = @obj.try(:custom_attributes) || {}
    custom_attributes.transform_keys(&:to_s)
  end

  private

  def message_sender_name(sender)
    return 'Bot' if sender.blank?
    return contact_name if sender.instance_of?(Contact)

    sender&.available_name || sender&.name
  end
end

class Opportunities::AutoCreateService
  pattr_initialize [:conversation!, :message]

  def perform
    @account = conversation.account.reload
    return unless eligible?

    conversation.contact.with_lock do
      return if @account.opportunities.open.exists?(contact_id: conversation.contact_id) || cooling_down?

      create_opportunity
    end
  rescue CustomExceptions::OpenOpportunityExists
    nil
  end

  private

  def eligible?
    @account.feature_enabled?('sales_pipeline') && @account.pipeline_stages.exists? &&
      @account.pipeline_auto_create_inbox_ids.include?(conversation.inbox_id) && incoming_message?
  end

  def cooling_down?
    previous = @account.opportunities.where(contact_id: conversation.contact_id).where.not(status: 'open').order(closed_at: :desc, id: :desc).first
    previous && previous.closed_at >= Time.current - @account.pipeline_reentry_days.days
  end

  def create_opportunity
    source, details = Opportunities::SourceResolver.new(conversation: conversation).perform
    Opportunities::CreateService.new(account: @account, contact: conversation.contact,
                                     attributes: { conversation: conversation, assignee_id: conversation.assignee_id },
                                     source: source, source_details: details, actor_type: 'system').perform
  end

  def incoming_message?
    if message
      message.persisted? && message.conversation_id == conversation.id && message.incoming? && !message.private? && message.sender_type == 'Contact'
    else
      conversation.messages.incoming.exists?(private: false, sender_type: 'Contact')
    end
  end
end

class Whatsapp::CampaignReplyPresenter
  def initialize(messages)
    @messages = messages.select(&:incoming?)
  end

  def perform
    return if @messages.empty?

    @messages.each { |message| message.campaign_reply = nil }
    present_confirmed
    present_possible
  end

  private

  def present_confirmed
    targets = confirmed_targets
    return if targets.empty?

    campaigns = Campaign.where(id: targets.values.map { |message| message.additional_attributes['campaign_id'] }).index_by(&:id)
    first_replies = first_confirmed_replies(targets)
    @messages.each do |message|
      target = targets[message.content_attributes['in_reply_to']]
      next unless target && target.conversation_id == message.conversation_id

      campaign = campaigns[target.additional_attributes['campaign_id']]
      message.campaign_reply = confirmed_reply(message, target, campaign, first_replies)
    end
  end

  def confirmed_targets
    target_ids = @messages.filter_map { |message| message.content_attributes['in_reply_to'] }
    return {} if target_ids.empty?

    Message.where(id: target_ids, account_id: @messages.map(&:account_id))
           .where("additional_attributes ->> 'campaign_id' IS NOT NULL")
           .where("(content_attributes #>> '{}')::jsonb ->> 'external_echo' = 'true'")
           .includes(attachments: { file_attachment: :blob }).index_by(&:id)
  end

  def confirmed_reply(message, target, campaign, first_replies)
    return { kind: 'continuation' } unless first_replies[target.id] == message.id && campaign

    confirmed_payload(target, campaign)
  end

  def first_confirmed_replies(targets)
    references = Message.where(account_id: @messages.map(&:account_id), source_id: targets.values.map(&:source_id))
                        .where("additional_attributes ->> 'campaign_id' IS NOT NULL").pluck(:id, :source_id, :conversation_id)
    first_replies = Message.incoming.where(conversation_id: references.map(&:last))
                           .where("(content_attributes #>> '{}')::jsonb ->> 'in_reply_to' IN (?)", references.map(&:first).map(&:to_s))
                           .reorder(nil).group("(content_attributes #>> '{}')::jsonb ->> 'in_reply_to'").minimum(:id)
    first_by_source = earliest_source_replies(references, first_replies)
    targets.transform_values { |target| first_by_source[target.source_id] }
  end

  def earliest_source_replies(references, first_replies)
    references.group_by { |_id, source_id, _conversation_id| source_id }.transform_values do |records|
      records.filter_map { |id, _source_id, _conversation_id| first_replies[id.to_s] }.min
    end
  end

  def confirmed_payload(target, campaign)
    {
      kind: 'confirmed', title: campaign.title, content: target.content,
      template: target.content_attributes['whatsapp_template'] || target.additional_attributes['template_params'],
      attachments: target.attachments.map(&:dashboard_data)
    }
  end

  def present_possible
    recipient_ids = @messages.filter_map { |message| message.additional_attributes['possible_campaign_recipient_id'] }
    return if recipient_ids.empty?

    inbox_preloads = [:channel, { avatar_attachment: :blob }]
    recipients = CampaignRecipient.where(id: recipient_ids, account_id: @messages.map(&:account_id))
                                  .includes(contact: [:account, :assigned_agent], inbox: inbox_preloads,
                                            campaign: [:account, :sender, { inbox: inbox_preloads }]).index_by(&:id)
    @messages.each do |message|
      recipient = recipients[message.additional_attributes['possible_campaign_recipient_id']]
      next unless recipient

      message.campaign_reply = possible_payload(recipient)
    end
  end

  def possible_payload(recipient)
    campaign = recipient.campaign
    params = Whatsapp::LiquidTemplateProcessorService.new(campaign: campaign,
                                                          contact: recipient.contact).process_template_params(campaign.template_params)
    return if params.blank?

    template_message = Message.new(inbox: recipient.inbox, additional_attributes: { 'template_params' => params })
    template = Whatsapp::TemplateMessageSnapshotService.new(template_message).perform || params.slice('name', 'category', 'language')
    header = params.dig('processed_params', 'header')
    attachments = if header.is_a?(Hash) && header['media_url'].present?
                    [{ file_type: header['media_type'], data_url: header['media_url'] }]
                  else
                    []
                  end
    content = recipient.message_content.presence || campaign.message.presence || campaign.title
    { kind: 'possible', title: campaign.title, content: content, template: template, attachments: attachments }
  end
end

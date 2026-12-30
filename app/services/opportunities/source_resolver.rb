class Opportunities::SourceResolver
  pattr_initialize [:conversation!]

  def perform
    campaign = conversation.campaign
    return ['campaign', { campaign_id: campaign.id, title: campaign.title }] if campaign

    referral = first_referral
    return ['ad', referral.slice('headline', 'source_url', 'source_type', 'source_id')] if referral

    previous = conversation.account.opportunities.where(contact_id: conversation.contact_id).where.not(status: 'open').exists?
    [previous ? 'repeat' : 'organic', {}]
  end

  def first_referral
    # Runs on every customer message of an organic sale: let the database discard messages without a referral.
    conversation.messages.incoming.where(private: false, sender_type: 'Contact')
                .where('messages.content_attributes::text LIKE ?', '%referral%').order(:created_at, :id).each do |message|
      referral = message.content_attributes['referral']
      return referral if referral.present?
    end
    nil
  end
end

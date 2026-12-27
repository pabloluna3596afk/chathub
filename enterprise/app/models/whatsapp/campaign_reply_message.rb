module Whatsapp::CampaignReplyMessage
  def self.prepended(base)
    base.attr_accessor :campaign_reply
  end

  def dashboard_event_data(data = push_event_data)
    Whatsapp::CampaignReplyPresenter.new([self]).perform unless instance_variable_defined?(:@campaign_reply)
    payload = super(data)
    campaign_reply ? payload.merge(campaign_reply: campaign_reply) : payload
  end

  def dashboard_additional_attributes
    super.except('possible_campaign_recipient_id')
  end
end

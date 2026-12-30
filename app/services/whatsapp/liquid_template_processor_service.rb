class Whatsapp::LiquidTemplateProcessorService
  pattr_initialize [:campaign!, :contact!]

  attr_reader :resolution_error, :resolution_failure

  def process_template_params(template_params)
    @resolution_error = nil
    @resolution_failure = nil
    return template_params if template_params.blank?

    copy = template_params.deep_dup
    return copy if copy['processed_params'].blank?

    drops = Variables::ContextFactory.new(account: campaign.account, records: { campaign: campaign, contact: contact }).build(surface: 'campaign')
    rendered = Variables::DeliveryRenderer.new(drops: drops, whatsapp_template: true).render(copy['processed_params'], path: 'processed_params')
    copy.merge('processed_params' => rendered)
  rescue Variables::DeliveryRenderer::Error => e
    @resolution_error = e.message
    @resolution_failure = { path: e.path.delete_prefix('processed_params.'), status: e.status }
    nil
  end
end

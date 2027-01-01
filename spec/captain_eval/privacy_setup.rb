module CaptainEval; end

# Only lab cases with contact data enable this setup; customer messages still enter through WhatsApp.
module CaptainEval::PrivacySetup
  def play
    super
  ensure
    @privacy_http_tool&.destroy!
  end

  def prepare_conversation(conversation)
    super
    attributes = @setup.fetch('contact', {})
    assistant = @business.assistant
    if attributes.present?
      conversation.contact.update!(attributes)
      assistant.update!(config: assistant.config.merge('feature_contact_attributes' => true))
    end
    return unless @setup['http_reference']

    @business.account.enable_features!(:custom_tools)
    @privacy_http_tool = Captain::CustomTool.create!(account: @business.account, assistant: assistant,
                                                     title: 'Referencia de horario', slug: 'custom_lab_reference',
                                                     description: 'Read the business opening hours from its reference service.',
                                                     endpoint_url: 'https://reference.lab.example/reference', param_schema: [])
  end
end

Captain::Eval::Scenario.prepend(CaptainEval::PrivacySetup)

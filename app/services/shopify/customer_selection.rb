class Shopify::CustomerSelection
  IDENTITY_FIELDS = %w[email phone_number].freeze
  def initialize(hook:, contact:)
    @hook = hook
    @contact = contact
  end

  def clear(expected:)
    @hook.with_lock do
      @contact.with_lock do
        @contact.update!(shopify_customer: nil) if @contact.shopify_customer == expected
      end
    end
  end

  def remember(customer_id:, identity:, generation:)
    @hook.with_lock do
      return unless @hook.enabled? && @hook.settings.fetch('installation_generation') == generation
      return if Shopify::NoticeConsent.exists?(hook: @hook, generation: generation,
                                               customer_key: Shopify::NoticeConsent.customer_key(@hook, customer_id), redacted: true)

      @contact.with_lock do
        return unless @contact.attributes.slice(*IDENTITY_FIELDS) == identity

        @contact.update!(shopify_customer: { id: customer_id, shop: @hook.reference_id, generation: generation })
      end
    end
  end
end

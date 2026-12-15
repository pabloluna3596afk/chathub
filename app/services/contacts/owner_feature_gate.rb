class Contacts::OwnerFeatureGate
  def self.ensure_available!(account)
    return if account.contact_owner_enabled?

    raise CustomExceptions::ContactOwner.new(reason: 'unavailable')
  end

  def self.validate_surface!(account, columns: [], payload: [])
    uses_owner = Array(columns).intersect?(%w[assigned_agent assigned_agent_id]) ||
                 Array(payload).any? { |filter| (filter[:attribute_key] || filter['attribute_key']) == 'assigned_agent_id' }
    ensure_available!(account) if uses_owner
  end
end

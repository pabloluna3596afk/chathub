module ContactOwnerRoutingHandler
  extend ActiveSupport::Concern

  included do
    has_one :contact_owner_routing, dependent: :destroy
    attr_accessor :contact_owner_routing_write

    before_save :invalidate_contact_owner_routing
  end

  def contact_owner_reservation
    contact_owner_routing&.reservation_data
  end

  def cancel_contact_owner_routing!
    return unless account.contact_owner_enabled? || contact_owner_routing

    row = contact_owner_routing || build_contact_owner_routing(inbox_id: inbox_id)
    row.update!(state: 'manual', expires_at: nil, token: SecureRandom.uuid)
  end

  def prepare_contact_owner_assignment
    return false if ContactOwners::RoutingService.new(self).automatic_assignment_blocked?

    cancel_contact_owner_routing!
    true
  end

  private

  def invalidate_contact_owner_routing
    return if new_record? || contact_owner_routing_write
    return unless contact_owner_routing_invalidated?

    self.class.lock.find(id)
    association(:contact_owner_routing).reset
    row = contact_owner_routing
    return unless row

    if will_save_change_to_status? && !open?
      row.destroy!
      association(:contact_owner_routing).reset
      return
    end

    row.update!(state: 'manual', expires_at: nil, token: SecureRandom.uuid)
  end

  def contact_owner_routing_invalidated?
    %w[assignee_id team_id inbox_id ai_assignee_type].any? { |attribute| will_save_change_to_attribute?(attribute) } ||
      (will_save_change_to_status? && !open?)
  end
end

class ContactOwners::SweepJob < ApplicationJob
  queue_as :scheduled_jobs

  def self.enqueue_for_owner(account_id, owner_id)
    waiting = ContactOwnerRouting.waiting.joins(:conversation).where(owner_id: owner_id, conversations: { account_id: account_id })
    perform_later(account_id, owner_id) if waiting.exists?
  end

  # Scan all reservations: this also recovers a lost presence job, plan changes and
  # memberships removed while an owner was away, without extending the deadline.
  def perform(account_id = nil, owner_id = nil)
    scope = ContactOwnerRouting.waiting.joins(:conversation)
    scope = scope.where(conversations: { account_id: account_id }, owner_id: owner_id) if account_id
    scope.find_each { |row| ContactOwners::ReservationJob.perform_later(row.conversation_id, row.token) }
  end
end

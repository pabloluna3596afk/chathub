# Mirrors Inboxes::UnassignRemovedMembersJob: active sales lose the removed owner, closed ones keep it.
class Opportunities::UnassignRemovedMembersJob < ApplicationJob
  queue_as :low

  def perform(inbox, user_ids)
    account = inbox.account
    removed_ids = user_ids - inbox.inbox_members.where(user_id: user_ids).pluck(:user_id)
    return if removed_ids.empty?

    account.opportunities.open.where(inbox_id: inbox.id, assignee_id: removed_ids).find_each do |opportunity|
      next unless unassign(opportunity, removed_ids)

      Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_UPDATED, Time.current, opportunity: opportunity, account: account)
    end
  end

  private

  def unassign(opportunity, removed_ids)
    opportunity.with_lock do
      next false unless opportunity.status == 'open' && removed_ids.include?(opportunity.assignee_id)

      opportunity.update!(assignee: nil)
    end
  end
end

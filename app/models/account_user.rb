# == Schema Information
#
# Table name: account_users
#
#  id                       :bigint           not null, primary key
#  active_at                :datetime
#  auto_offline             :boolean          default(TRUE), not null
#  availability             :integer          default("online"), not null
#  role                     :integer          default("agent")
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  account_id               :bigint
#  agent_capacity_policy_id :bigint
#  custom_role_id           :bigint
#  inviter_id               :bigint
#  user_id                  :bigint
#
# Indexes
#
#  index_account_users_on_account_id                (account_id)
#  index_account_users_on_agent_capacity_policy_id  (agent_capacity_policy_id)
#  index_account_users_on_custom_role_id            (custom_role_id)
#  index_account_users_on_user_id                   (user_id)
#  uniq_user_id_per_account_id                      (account_id,user_id) UNIQUE
#

class AccountUser < ApplicationRecord
  include AvailabilityStatusable

  belongs_to :account
  belongs_to :user
  belongs_to :inviter, class_name: 'User', optional: true

  before_destroy :detach_calendar_resources

  enum :role, { agent: 0, administrator: 1 }
  enum :availability, { online: 0, offline: 1, busy: 2 }

  accepts_nested_attributes_for :account

  after_create_commit :notify_creation, :create_notification_setting
  after_destroy :notify_deletion, :remove_user_from_account, :clear_opportunity_assignees
  after_destroy_commit :close_account_streams, :broadcast_opportunities_unassigned
  after_save :update_presence_in_redis, if: :saved_change_to_availability?
  after_commit :invalidate_filtered_unread_count_visibility, on: [:create, :destroy]
  after_update_commit :invalidate_filtered_unread_count_visibility_update, if: :filtered_unread_count_visibility_changed?
  after_update_commit :invalidate_opportunities, if: :filtered_unread_count_visibility_changed?

  validates :user_id, uniqueness: { scope: :account_id }

  def create_notification_setting
    setting = user.notification_settings.new(account_id: account.id)
    setting.selected_email_flags = [:email_conversation_assignment]
    setting.selected_push_flags = [:push_conversation_assignment, :push_conversation_unanswered, :push_whatsapp_window_closing,
                                   :push_opportunity_stale]
    setting.save!
  end

  def remove_user_from_account
    ::Agents::DestroyJob.perform_later(account, user)
  end

  def clear_opportunity_assignees
    # Deleting an account removes its members in a later job, when the account no longer exists.
    return if account.blank?

    @unassigned_opportunity_ids = account.opportunities.where(assignee_id: user_id).pluck(:id)
    opportunities = account.opportunities.where(id: @unassigned_opportunity_ids)
    opportunities.update_all(assignee_id: nil, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  def permissions
    administrator? ? ['administrator'] : ['agent']
  end

  def push_event_data
    {
      id: id,
      availability: availability,
      role: role,
      user_id: user_id
    }
  end

  private

  def detach_calendar_resources
    # The person and their bookings survive removing their optional CRM membership.
    CalendarResource.where(account_id: account_id, user_id: user_id).update_all(user_id: nil) # rubocop:disable Rails/SkipsModelValidations
  end

  def notify_creation
    Rails.configuration.dispatcher.dispatch(AGENT_ADDED, Time.zone.now, account: account)
  end

  def notify_deletion
    Rails.configuration.dispatcher.dispatch(AGENT_REMOVED, Time.zone.now, account: account)
  end

  def close_account_streams
    ActionCable.server.broadcast(RoomChannel.account_user_stream(account_id, user_id), { event: 'account_user.removed' })
  end

  # A new role can hide sales that are open on the screen of this person.
  def invalidate_opportunities
    return unless account.feature_enabled?('sales_pipeline')

    ActionCableBroadcastJob.perform_later([user.pubsub_token], Events::Types::OPPORTUNITY_INVALIDATED,
                                          { account_id: account_id, access_changed: true })
  end

  def broadcast_opportunities_unassigned
    return if @unassigned_opportunity_ids.blank? || !account.feature_enabled?('sales_pipeline')

    @unassigned_opportunity_ids.each do |id|
      Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_UPDATED, Time.zone.now,
                                              opportunity: Opportunity.find_by(id: id), account: account)
    end
  end

  def update_presence_in_redis
    OnlineStatusTracker.set_status(account.id, user.id, availability)
  end

  def filtered_unread_count_visibility_changed?
    previous_changes.key?('role') || previous_changes.key?('custom_role_id')
  end

  def invalidate_filtered_unread_count_visibility
    ::Conversations::UnreadCounts::FilteredCountInvalidator.new(account).user_visibility_changed!(user_id: user_id)
  end

  def invalidate_filtered_unread_count_visibility_update
    dispatch_account_cache_invalidated if invalidate_filtered_unread_count_visibility
  end

  def dispatch_account_cache_invalidated
    Rails.configuration.dispatcher.dispatch(ACCOUNT_CACHE_INVALIDATED, Time.zone.now, account: account, cache_keys: account.cache_keys)
  end
end

AccountUser.prepend_mod_with('AccountUser')
AccountUser.include_mod_with('Audit::AccountUser')
AccountUser.include_mod_with('Concerns::AccountUser')

# Tells the owner of a sale, once per stay in a stage, that it has reached the limit of days of that stage.
class Opportunities::StaleAlertService
  pattr_initialize [:opportunity!]

  # Everything is checked again under the lock: the sale can be moved, closed or alerted by another worker meanwhile.
  def perform
    opportunity.with_lock do
      next unless Opportunity.stale_alert_due.exists?(opportunity.id)

      delivered = recipients.filter_map { |user| notify(user) }
      # The receipt is internal: it must not touch updated_at nor validate a sale nobody is editing.
      opportunity.update_column(:stale_notified_at, Time.current) if delivered.any? # rubocop:disable Rails/SkipsModelValidations
    end
  rescue ActiveRecord::RecordNotFound
    nil
  end

  private

  def recipients
    owner = opportunity.assignee
    owner && visible_to?(owner) ? [owner] : opportunity.account.administrators
  end

  def visible_to?(user)
    account = opportunity.account
    Opportunities::PermissionFilterService.new(account.opportunities.where(id: opportunity.id), user, account).perform.exists?
  end

  # Notifications are built around conversations, so the sale only takes that place when it has none.
  def notify(user)
    conversation = opportunity.conversation
    NotificationBuilder.new(
      notification_type: 'opportunity_stale', user: user, account: opportunity.account,
      primary_actor: conversation || opportunity, secondary_actor: conversation && opportunity,
      meta: { days: opportunity.days_in_stage, stage: opportunity.pipeline_stage.name }
    ).perform
  end
end

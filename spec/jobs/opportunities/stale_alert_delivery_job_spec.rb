require 'rails_helper'

RSpec.describe 'Sales alert delivery', type: :job do
  let(:account) { create(:account).tap { |record| record.enable_features!('sales_pipeline') } }
  let(:inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:sale) { create(:opportunity, account: account, contact: conversation.contact, conversation: conversation) }
  let(:notification) do
    create(:notification, account: account, user: agent, primary_actor: conversation, secondary_actor: sale,
                          notification_type: 'opportunity_stale', meta: { days: 5, stage: 'Quote' })
  end

  it 'checks access again for queued push and email after the recipient loses the inbox' do
    membership = create(:inbox_member, user: agent, inbox: inbox)
    alert = notification
    membership.destroy!
    service = Notification::PushNotificationService.new(notification: alert)
    allow(Notification::PushNotificationService).to receive(:new).and_return(service)
    allow(service).to receive(:user_subscribed_to_notification?)

    push_job = enqueued_jobs.find { |job| job[:job] == Notification::PushNotificationJob }
    push_job.fetch(:job).perform_now(alert)
    expect(service).not_to have_received(:user_subscribed_to_notification?)

    with_modified_env SMTP_ADDRESS: 'smtp.example.com' do
      expect do
        AgentNotifications::ConversationNotificationsMailer.with(account: account).proactive_alert(alert).deliver_now
      end.not_to(change { ActionMailer::Base.deliveries.count })
    end
  end

  it 'delivers the queued push while access is retained' do
    create(:inbox_member, user: agent, inbox: inbox)
    service = Notification::PushNotificationService.new(notification: notification)
    allow(Notification::PushNotificationService).to receive(:new).with(notification: notification).and_return(service)
    allow(service).to receive(:user_subscribed_to_notification?).and_return(false)

    push_job = enqueued_jobs.find { |job| job[:job] == Notification::PushNotificationJob }
    push_job.fetch(:job).perform_now(notification)

    expect(service).to have_received(:user_subscribed_to_notification?)
  end

  it 'suppresses queued delivery after Sales is disabled or the sale is deleted' do
    create(:inbox_member, user: agent, inbox: inbox)
    alert = notification
    account.disable_features!('sales_pipeline')
    expect(alert).not_to be_opportunity_stale_accessible
    account.enable_features!('sales_pipeline')
    sale.destroy!
    expect(alert).not_to be_opportunity_stale_accessible
  end
end

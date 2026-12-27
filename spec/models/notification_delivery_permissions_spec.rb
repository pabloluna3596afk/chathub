require 'rails_helper'

RSpec.describe Notification do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent, confirmed_at: Time.current) }
  let(:inbox) { create(:inbox, account: account) }
  let!(:inbox_member) { create(:inbox_member, inbox: inbox, user: agent) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: agent) }
  let(:notification) do
    NotificationBuilder.new(notification_type: 'conversation_unanswered', account: account, user: agent,
                            primary_actor: conversation, meta: { waiting_minutes: 120, level: 1 }).perform
  end
  let(:mailer) { AgentNotifications::ConversationNotificationsMailer.new }

  # CI has no SMTP server, so the app boots with sendmail; capture the emails in memory instead.
  around do |example|
    previous_method = ActionMailer::Base.delivery_method
    ActionMailer::Base.delivery_method = :test
    example.run
  ensure
    ActionMailer::Base.delivery_method = previous_method
  end

  before do
    agent.notification_settings.find_by!(account: account).update!(
      selected_email_flags: [:email_conversation_unanswered], selected_push_flags: [:push_conversation_unanswered]
    )
    create(:notification_subscription, :browser_push, user: agent)
    allow(WebPush).to receive(:payload_send)
    allow(AgentNotifications::ConversationNotificationsMailer).to receive(:new).and_return(mailer)
    allow(mailer).to receive(:smtp_config_set_or_development?).and_return(true)
  end

  it 'does not deliver an already queued email after inbox access is removed' do
    delivery = AgentNotifications::ConversationNotificationsMailer.with(account: account).proactive_alert(notification)
    inbox_member.destroy!

    expect { delivery.deliver_now }.not_to change(ActionMailer::Base.deliveries, :size)
  end

  it 'does not send an already queued push after inbox access is removed' do
    expect(notification).to be_persisted
    inbox_member.destroy!

    with_modified_env VAPID_PUBLIC_KEY: 'test' do
      Notification::PushNotificationJob.perform_now(notification)
    end

    expect(WebPush).not_to have_received(:payload_send)
  end

  it 'does not deliver an already queued email after account membership is removed' do
    delivery = AgentNotifications::ConversationNotificationsMailer.with(account: account).proactive_alert(notification)
    account.account_users.find_by!(user: agent).destroy!

    expect { delivery.deliver_now }.not_to change(ActionMailer::Base.deliveries, :size)
  end

  it 'delivers an email while the recipient still has access' do
    delivery = AgentNotifications::ConversationNotificationsMailer.with(account: account).proactive_alert(notification)

    expect { delivery.deliver_now }.to change(ActionMailer::Base.deliveries, :size).by(1)
  end

  it 'does not log the customer identity when sending an alert' do
    conversation.contact.update!(name: 'Private Customer F1')
    expect(notification).to be_persisted
    allow(Rails.logger).to receive(:info)

    with_modified_env VAPID_PUBLIC_KEY: 'test' do
      Notification::PushNotificationJob.perform_now(notification)
    end

    expect(WebPush).to have_received(:payload_send).once
    expect(Rails.logger).not_to have_received(:info).with(a_string_including('Private Customer F1'))
  end

  it 'does not log the customer identity when sending an alert email' do
    conversation.contact.update!(name: 'Private Customer F1')
    delivery = AgentNotifications::ConversationNotificationsMailer.with(account: account).proactive_alert(notification)
    allow(Rails.logger).to receive(:info)

    expect { delivery.deliver_now }.to change(ActionMailer::Base.deliveries, :size).by(1)

    expect(Rails.logger).not_to have_received(:info).with(a_string_including('Private Customer F1'))
  end
end

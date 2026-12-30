require 'rails_helper'

RSpec.describe Notification do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent, confirmed_at: Time.current) }
  let(:inbox) { create(:inbox, account: account) }
  let!(:membership) { create(:inbox_member, inbox: inbox, user: agent) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:message) { create(:message, account: account, conversation: conversation, content: 'Private customer detail') }
  let(:notification) do
    create(:notification, notification_type: :conversation_mention, account: account, user: agent,
                          primary_actor: conversation, secondary_actor: message)
  end
  let(:mailer) { AgentNotifications::ConversationNotificationsMailer.new }
  let(:delivery) do
    AgentNotifications::ConversationNotificationsMailer.with(account: account).conversation_mention(conversation, agent, message)
  end

  around do |example|
    previous = ActionMailer::Base.delivery_method
    ActionMailer::Base.delivery_method = :test
    example.run
  ensure
    ActionMailer::Base.delivery_method = previous
  end

  before do
    agent.notification_settings.find_by!(account: account).update!(
      selected_email_flags: [:email_conversation_mention], selected_push_flags: [:push_conversation_mention]
    )
    create(:notification_subscription, :browser_push, user: agent)
    allow(WebPush).to receive(:payload_send)
    allow(AgentNotifications::ConversationNotificationsMailer).to receive(:new).and_return(mailer)
    allow(mailer).to receive(:smtp_config_set_or_development?).and_return(true)
    notification
  end

  it 'does not deliver a queued ordinary email after inbox access is revoked' do
    membership.destroy!

    expect { delivery.deliver_now }.not_to change(ActionMailer::Base.deliveries, :size)
  end

  it 'does not deliver a queued ordinary email after account membership is revoked' do
    account.account_users.find_by!(user: agent).destroy!

    expect { delivery.deliver_now }.not_to change(ActionMailer::Base.deliveries, :size)
  end

  it 'does not send a queued ordinary push after inbox access is revoked' do
    membership.destroy!
    with_modified_env VAPID_PUBLIC_KEY: 'test' do
      Notification::PushNotificationJob.perform_now(notification)
    end

    expect(WebPush).not_to have_received(:payload_send)
  end

  it 'does not send a queued ordinary push after account membership is revoked' do
    account.account_users.find_by!(user: agent).destroy!
    with_modified_env VAPID_PUBLIC_KEY: 'test' do
      Notification::PushNotificationJob.perform_now(notification)
    end

    expect(WebPush).not_to have_received(:payload_send)
  end

  it 'preserves ordinary email and push for an authorized recipient' do
    expect { delivery.deliver_now }.to change(ActionMailer::Base.deliveries, :size).by(1)
    with_modified_env VAPID_PUBLIC_KEY: 'test' do
      Notification::PushNotificationJob.perform_now(notification)
    end

    expect(WebPush).to have_received(:payload_send).once
  end

  it 'does not broadcast an ordinary notification serialized before access was revoked' do
    data = { account_id: account.id, notification: notification.push_event_data }
    membership.destroy!
    allow(ActionCable.server).to receive(:broadcast)

    ActionCableBroadcastJob.perform_now([agent.pubsub_token], 'notification.created', data)

    expect(ActionCable.server).not_to have_received(:broadcast)
  end

  it 'hides ordinary notifications and their counts after inbox access is revoked' do
    membership.destroy!
    finder = NotificationFinder.new(agent, account)

    expect(finder.notifications).not_to include(notification)
    expect(finder.count).to eq(0)
    expect(finder.unread_count).to eq(0)
  end
end

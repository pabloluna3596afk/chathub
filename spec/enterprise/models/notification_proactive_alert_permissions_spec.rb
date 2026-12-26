require 'rails_helper'

RSpec.describe Notification do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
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
    create(:inbox_member, inbox: inbox, user: agent)
    role = create(:custom_role, account: account, permissions: ['conversation_participating_manage'])
    account.account_users.find_by!(user: agent).update!(custom_role: role)
    allow(AgentNotifications::ConversationNotificationsMailer).to receive(:new).and_return(mailer)
    allow(mailer).to receive(:smtp_config_set_or_development?).and_return(true)
  end

  it 'does not deliver a queued alert after reassignment removes access for the recipient' do
    delivery = AgentNotifications::ConversationNotificationsMailer.with(account: account).proactive_alert(notification)
    conversation.update!(assignee: create(:user, account: account))

    expect { delivery.deliver_now }.not_to change(ActionMailer::Base.deliveries, :size)
  end

  it 'delivers to a participant who retains access after reassignment' do
    delivery = AgentNotifications::ConversationNotificationsMailer.with(account: account).proactive_alert(notification)
    create(:conversation_participant, account: account, conversation: conversation, user: agent)
    conversation.update!(assignee: create(:user, account: account))

    expect { delivery.deliver_now }.to change(ActionMailer::Base.deliveries, :size).by(1)
  end
end

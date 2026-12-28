require 'rails_helper'

RSpec.describe InternalTasks::DueNotificationsJob do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }
  let(:task) { conversation.internal_tasks.create!(title: 'Send invoice', created_by: administrator, assigned_to: agent, due_at: 1.minute.ago) }

  before do
    account.enable_features!('internal_tasks')
    create(:inbox_member, inbox: conversation.inbox, user: agent)
  end

  it 'notifies the assignee once and never the customer' do
    task

    expect { 2.times { described_class.perform_now } }.to change(Notification, :count).by(1)

    notification = Notification.find_by!(notification_type: :internal_task_due)
    expect(notification).to have_attributes(user_id: agent.id, primary_actor: conversation, secondary_actor: task)
    expect(task.reload.due_notification_at).to be_nil
  end

  it 'respects email and push preferences while keeping the bell notification' do
    task
    agent.notification_settings.find_by!(account: account).update!(selected_email_flags: [], selected_push_flags: [])
    expect(Notification::PushNotificationJob).not_to receive(:perform_later)
    expect(Notification::EmailNotificationJob).not_to receive(:perform_later)

    described_class.perform_now

    expect(agent.notifications.where(notification_type: :internal_task_due).count).to eq(1)
  end

  it 'notifies authorized team members when there is no assignee' do
    team = create(:team, account: account)
    create(:team_member, team: team, user: agent)
    outsider = create(:user, account: account, role: :agent)
    create(:team_member, team: team, user: outsider)
    task.update!(assigned_to: nil, team: team)

    described_class.perform_now

    expect(Notification.where(notification_type: :internal_task_due).pluck(:user_id)).to eq([agent.id])
  end

  it 'does not notify anyone for an open pool task' do
    task.update!(assigned_to: nil)

    expect { described_class.perform_now }.not_to change(Notification, :count)
  end

  it 'does not notify after completion or a date change to the future' do
    task.update!(status: 'completed')
    expect { described_class.perform_now }.not_to change(Notification, :count)
    task.update!(status: 'pending', due_at: 1.day.from_now)
    expect { described_class.perform_now }.not_to change(Notification, :count)
  end

  it 'can notify again after rescheduling the due date' do
    task
    described_class.perform_now
    task.update!(due_at: 2.minutes.ago)

    expect { described_class.perform_now }.to change(Notification, :count).by(1)
  end

  it 'does not notify historical overdue tasks without an eligible marker' do
    task.update!(due_notification_at: nil)

    expect { described_class.perform_now }.not_to change(Notification, :count)
  end

  it 'does not include conversation messages or widget session data in the task notice' do
    create(:message, conversation: conversation, private: true, content: 'Confidential clinical note')
    task

    described_class.perform_now

    notice = Notification.internal_task_due.last!
    payload = notice.push_event_data
    expect(payload.fetch(:primary_actor)).to include(id: conversation.display_id, inbox_id: conversation.inbox_id)
    expect(payload.fetch(:primary_actor)).not_to have_key(:messages)
    expect(payload.fetch(:primary_actor)).not_to have_key(:contact_inbox)
    expect(payload.to_json).not_to include('Confidential clinical note')
  end

  it 'rechecks conversation access before delivery and excludes inaccessible bell counts' do
    task
    described_class.perform_now
    notification = Notification.find_by!(notification_type: :internal_task_due)
    conversation.inbox.inbox_members.find_by!(user: agent).destroy!

    expect(notification.proactive_alert_recipient_authorized?).to be(false)
    expect(NotificationFinder.new(agent, account).count).to eq(0)
    expect(NotificationFinder.new(agent, account).unread_count).to eq(0)
    task.update!(due_at: 2.minutes.ago)
    expect { described_class.perform_now }.not_to change(Notification, :count)
  end

  it 'keeps reminders for separate tasks in the same conversation' do
    task
    another = conversation.internal_tasks.create!(title: 'Call customer', created_by: administrator, assigned_to: agent, due_at: 1.minute.ago)
    described_class.perform_now
    ordinary = Notification.create!(user: agent, account: account, primary_actor: conversation, notification_type: :conversation_assignment)

    Notification::RemoveDuplicateNotificationJob.perform_now(ordinary)

    expect(Notification.where(notification_type: :internal_task_due).pluck(:secondary_actor_id)).to contain_exactly(task.id, another.id)
  end
end

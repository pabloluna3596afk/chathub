require 'rails_helper'

RSpec.describe Notification do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account) }
  let(:setting) { user.notification_settings.find_by!(account: account) }

  it 'stores both new preference flags in integer columns without changing old bits' do
    setting.update!(push_flags: 3, email_flags: 1)
    setting.selected_push_flags += %w[push_conversation_unanswered push_whatsapp_window_closing]
    setting.selected_email_flags += %w[email_whatsapp_window_closing]
    setting.save!

    expect(setting.reload.push_conversation_unanswered?).to be true
    expect(setting.push_whatsapp_window_closing?).to be true
    expect(setting.push_flags & 255).to eq(3)
    expect(setting.email_flags & 255).to eq(1)
    expect(setting.email_conversation_unanswered?).to be false
  end

  it 'defaults new memberships to push on and email off for these alerts' do
    expect(setting.push_conversation_unanswered?).to be true
    expect(setting.push_whatsapp_window_closing?).to be true
    expect(setting.email_conversation_unanswered?).to be false
    expect(setting.email_whatsapp_window_closing?).to be false
  end

  it 'keeps an existing profile opt-out' do
    setting.update!(push_flags: 0, email_flags: 0)

    expect do
      NotificationBuilder.new(notification_type: 'conversation_unanswered', account: account, user: user,
                              primary_actor: conversation, meta: { waiting_minutes: 120, level: 1 }).perform
    end.not_to have_enqueued_job(Notification::PushNotificationJob)
    expect(enqueued_jobs.pluck(:job)).not_to include(Notification::EmailNotificationJob)
  end

  it 'delivers email only when selected in the profile and only to the agent' do
    setting.update!(selected_email_flags: ['email_conversation_unanswered'])
    notification = NotificationBuilder.new(notification_type: 'conversation_unanswered', account: account, user: user,
                                           primary_actor: conversation, meta: { level: 2, waiting_minutes: 240 }).perform
    mailer = AgentNotifications::ConversationNotificationsMailer.with(account: account)
    delivery = instance_double(ActionMailer::MessageDelivery, deliver_later: true)
    allow(AgentNotifications::ConversationNotificationsMailer).to receive(:with).with(account: account).and_return(mailer)
    expect(mailer).to receive(:proactive_alert).with(notification).and_return(delivery)
    allow(account).to receive(:within_email_rate_limit?).and_return(true)

    Notification::EmailNotificationService.new(notification: notification).perform
  end

  it 'renders English and Spanish titles, including escalation' do
    user.update!(ui_settings: { 'locale' => 'es' })
    conversation.contact.update!(name: 'Valentina Ruiz')
    alert = create(:notification, account: account, user: user, primary_actor: conversation, notification_type: 'conversation_unanswered',
                                  meta: { level: 2, waiting_minutes: 120 })

    expect(alert.push_message_title).to eq('Valentina Ruiz lleva 2 horas esperando una respuesta')
    expect(alert.push_message_body).to eq(alert.push_message_title)
    user.update!(ui_settings: { 'locale' => 'en' })
    expect(alert.reload.push_message_title).to eq('Valentina Ruiz has been waiting 2 hours for a reply')
  end

  it 'names the contact and uses minutes below an hour, in both languages' do
    conversation.contact.update!(name: 'Valentina Ruiz')
    alert = create(:notification, account: account, user: user, primary_actor: conversation,
                                  notification_type: 'conversation_unanswered', meta: { waiting_minutes: 30, level: 1 })
    user.update!(ui_settings: { 'locale' => 'es' })
    expect(alert.push_message_title).to eq('Valentina Ruiz lleva 30 minutos esperando')
    user.update!(ui_settings: { 'locale' => 'en' })
    expect(alert.reload.push_message_title).to eq('Valentina Ruiz has been waiting 30 minutes')
  end

  it 'can still read the duration stored by alerts created before the inbox settings change' do
    alert = create(:notification, account: account, user: user, primary_actor: conversation,
                                  notification_type: 'conversation_unanswered', meta: { hours: 2, level: 1 })
    expect(alert.push_message_title).to include('2 hours')
  end

  it 'renders the internal email and links only to the account conversation' do
    alert = create(:notification, account: account, user: user, primary_actor: conversation, notification_type: 'whatsapp_window_closing')
    mailer = AgentNotifications::ConversationNotificationsMailer.new
    allow(AgentNotifications::ConversationNotificationsMailer).to receive(:new).and_return(mailer)
    allow(mailer).to receive(:smtp_config_set_or_development?).and_return(true)

    email = AgentNotifications::ConversationNotificationsMailer.with(account: account).proactive_alert(alert)

    expect(email.to).to eq([user.email])
    expect(email.subject).to eq(alert.proactive_alert_title)
    expect(email.body.decoded).to include("/app/accounts/#{account.id}/conversations/#{conversation.display_id}", 'Open conversation')
  end
end

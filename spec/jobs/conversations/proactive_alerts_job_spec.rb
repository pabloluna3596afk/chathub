require 'rails_helper'

RSpec.describe Conversations::ProactiveAlertsJob do
  let(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: agent) }

  before do
    travel_to Time.utc(2026, 12, 23, 16)
    create(:inbox_member, inbox: inbox, user: agent)
    account.update!(settings: account.settings.merge('proactive_alerts' => AccountProactiveAlerts::DEFAULTS.merge('enabled' => true)))
    create(:message, conversation: conversation, account: account, inbox: inbox, sender: conversation.contact, message_type: :incoming)
    conversation.update!(waiting_since: 3.hours.ago)
  end

  it 'creates one internal alert for the assignee without a message or a conversation-update automation' do
    expect(Rails.configuration.dispatcher).not_to receive(:dispatch).with(Events::Types::CONVERSATION_UPDATED, anything, anything)

    expect { 2.times { described_class.perform_now(account.id) } }.not_to(change { conversation.messages.count })

    expect(Notification.where(primary_actor: conversation).count).to eq(1)
    expect(Notification.last).to have_attributes(user: agent, notification_type: 'conversation_unanswered', meta: { 'level' => 1, 'hours' => 2 })
  end

  it 'does not repeat after the notification is deleted' do
    described_class.perform_now(account.id)
    Notification.where(primary_actor: conversation).destroy_all

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'does not alert on an empty conversation without a customer message' do
    conversation.messages.destroy_all

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'escalates once to administrators at twice the threshold' do
    admin = create(:user, account: account, role: :administrator)
    create(:account_user, user: admin, account: create(:account), role: :administrator)
    described_class.perform_now(account.id)

    travel 2.hours do
      2.times { described_class.perform_now(account.id) }
    end

    expect(Notification.where(user: admin).sole.meta['level']).to eq(2)
    expect(Notification.where(user: agent).count).to eq(1)
  end

  it 'allows disabling escalation' do
    admin = create(:user, account: account, role: :administrator)
    account.update!(settings: account.settings.merge('proactive_alerts' => account.proactive_alert_settings.merge('escalate' => false)))
    conversation.update!(waiting_since: 5.hours.ago)

    described_class.perform_now(account.id)

    expect(Notification.where(user: admin)).to be_empty
    expect(Notification.where(user: agent).count).to eq(1)
  end

  it 'starts a new case only after a response and a new customer message' do
    described_class.perform_now(account.id)
    create(:message, conversation: conversation, account: account, sender: agent, message_type: :outgoing)
    expect(conversation.reload.waiting_since).to be_nil
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)

    travel 1.minute
    create(:message, conversation: conversation, account: account, sender: conversation.contact, message_type: :incoming)
    travel 3.hours
    described_class.perform_now(account.id)
    expect(Notification.where(user: agent).count).to eq(2)
  end

  it 'keeps the same case when another customer message arrives before a response' do
    described_class.perform_now(account.id)
    create(:message, conversation: conversation, account: account, sender: conversation.contact, message_type: :incoming)

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'uses account-local weekdays and hours, including an overnight UTC date boundary' do
    account.update!(settings: account.settings.merge('proactive_alerts' => account.proactive_alert_settings.merge('start_hour' => 18,
                                                                                                                  'end_hour' => 20)))
    travel_to Time.utc(2026, 12, 24, 0, 30)

    described_class.perform_now(account.id)

    expect(Notification.where(user: agent).count).to eq(1)
  end

  it 'skips a day excluded in the account timezone' do
    account.update!(settings: account.settings.merge('proactive_alerts' => account.proactive_alert_settings.merge(
      'working_days' => [4], 'start_hour' => 0, 'end_hour' => 24
    )))
    travel_to Time.utc(2026, 12, 24, 0, 30)

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'uses DST in the account timezone' do
    account.update!(reporting_timezone: 'America/New_York')
    travel_to Time.utc(2026, 7, 8, 13, 30)
    conversation.update!(waiting_since: 3.hours.ago)

    described_class.perform_now(account.id)

    expect(Notification.where(user: agent).count).to eq(1)
  end

  it 'defers outside the account schedule and alerts once when it opens' do
    conversation.update!(waiting_since: Time.utc(2026, 12, 23, 10))
    travel_to Time.utc(2026, 12, 23, 13)
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
    travel_to Time.utc(2026, 12, 23, 14)

    described_class.perform_now(account.id)

    expect(Notification.where(user: agent).count).to eq(1)
  end

  it 'also respects the inbox business hours' do
    inbox.update!(working_hours_enabled: true, timezone: 'America/Guayaquil')
    inbox.working_hours.each { |hours| hours.update!(closed_all_day: true, open_all_day: false) }

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'excludes Captain even if its assigned conversation is open' do
    assistant = create(:captain_assistant, account: account)
    conversation.update!(assignee: nil, ai_assignee: assistant)

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  %w[pending snoozed resolved].each do |status|
    it "excludes #{status} conversations" do
      conversation.update!(status: status)

      expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
    end
  end

  it 'does not notify someone who lost access or left the account' do
    inbox.inbox_members.where(user: agent).destroy_all

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
    AccountUser.where(account: account, user: agent).destroy_all
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'uses inbox members with permission when no person is assigned' do
    outsider = create(:user, account: create(:account))
    conversation.update!(assignee: nil)

    described_class.perform_now(account.id)

    expect(Notification.where(user: agent).count).to eq(1)
    expect(Notification.where(user: outsider)).to be_empty
  end

  it 'respects an Enterprise role that permits only participating conversations' do
    role = create(:custom_role, account: account, permissions: ['conversation_participating_manage'])
    AccountUser.find_by!(account: account, user: agent).update!(custom_role: role)
    conversation.update!(assignee: nil)

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'rolls back notifications and receipts together and can retry after a failure' do
    allow(NotificationBuilder).to receive(:new).and_wrap_original do |original, **params|
      builder = original.call(**params)
      allow(builder).to receive(:perform).and_wrap_original do |perform|
        perform.call
        raise 'interrupted'
      end
      builder
    end

    expect { described_class.perform_now(account.id) }.to raise_error('interrupted')
    expect(Notification.where(primary_actor: conversation)).to be_empty
    expect(conversation.reload.additional_attributes).not_to have_key(Conversations::ProactiveAlertService::RECEIPTS_KEY)
    allow(NotificationBuilder).to receive(:new).and_call_original

    described_class.perform_now(account.id)

    expect(Notification.where(primary_actor: conversation).count).to eq(1)
  end

  it 'does not process disabled or suspended accounts' do
    account.update!(settings: {})
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
    account.update!(status: :suspended, settings: { 'proactive_alerts' => { 'enabled' => true } })
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  context 'with WhatsApp' do
    let(:inbox) do
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false).inbox
    end

    before do
      conversation.messages.last.update!(created_at: 23.hours.ago)
    end

    it 'warns once before expiry, using the existing window service' do
      expect { 2.times { described_class.perform_now(account.id) } }.not_to(change { conversation.messages.count })

      alert = Notification.whatsapp_window_closing.sole
      expect(alert.user).to eq(agent)
      expect(alert.meta['expires_at']).to eq(1.hour.from_now.to_i)
    end

    it 'does not warn after expiry or on its exact boundary' do
      conversation.messages.last.update!(created_at: 24.hours.ago)

      described_class.perform_now(account.id)

      expect(Notification.whatsapp_window_closing).to be_empty
    end

    it 'does not warn for a new customer window that is not near expiry' do
      conversation.messages.last.update!(created_at: 1.hour.ago)

      described_class.perform_now(account.id)

      expect(Notification.whatsapp_window_closing).to be_empty
    end

    it 'rearms the window alert when the customer starts another window' do
      described_class.perform_now(account.id)
      create(:message, conversation: conversation, account: account, sender: conversation.contact, message_type: :incoming)
      travel 23.hours do
        described_class.perform_now(account.id)
      end

      expect(Notification.whatsapp_window_closing.count).to eq(2)
    end

    it 'does not use window alerts for other channels' do
      web_inbox = create(:inbox, account: account)
      conversation.update!(inbox: web_inbox)

      described_class.perform_now(account.id)

      expect(Notification.whatsapp_window_closing).to be_empty
    end
  end
end

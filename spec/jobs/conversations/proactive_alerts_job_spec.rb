require 'rails_helper'

RSpec.describe Conversations::ProactiveAlertsJob do
  let(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: agent) }

  before do
    travel_to Time.utc(2026, 1, 1)
    create(:inbox_member, inbox: inbox, user: agent)
    inbox.update!(proactive_alerts: { enabled: true })
    travel_to Time.utc(2026, 12, 23, 16)
    create(:message, conversation: conversation, account: account, inbox: inbox, sender: conversation.contact, message_type: :incoming)
    conversation.update!(waiting_since: 3.hours.ago)
  end

  def switched_on_long_ago(inbox)
    # rubocop:disable Rails/SkipsModelValidations
    inbox.update_column(:proactive_alerts, inbox.proactive_alerts.merge('enabled_since' => 1.year.ago.iso8601, 'escalate_since' => 1.year.ago.iso8601))
    # rubocop:enable Rails/SkipsModelValidations
  end

  it 'ignores conversations already waiting when the inbox is switched on until the customer writes again' do
    admin = create(:user, account: account, role: :administrator)
    travel 1.minute
    inbox.update!(proactive_alerts: { enabled: false })
    inbox.update!(proactive_alerts: { enabled: true })
    travel 6.hours
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)

    create(:message, conversation: conversation, account: account, sender: conversation.contact, message_type: :incoming)
    travel 1.hour
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
    travel 1.hour
    2.times { described_class.perform_now(account.id) }

    expect(Notification.where(user: agent).sole.meta).to include('level' => 1, 'waiting_minutes' => 120)
    expect(Notification.where(user: admin)).to be_empty
  end

  it 'alerts for conversations that start waiting after the inbox is switched on' do
    travel 1.minute
    inbox.update!(proactive_alerts: { enabled: false })
    inbox.update!(proactive_alerts: { enabled: true })
    travel 1.hour
    recent = create(:conversation, account: account, inbox: inbox, assignee: agent)
    create(:message, conversation: recent, account: account, inbox: inbox, sender: recent.contact, message_type: :incoming)
    travel 2.hours

    described_class.perform_now(account.id)

    expect(Notification.sole.primary_actor).to eq(recent)
  end

  it 'does not escalate old waits when only the administrator alert is switched on' do
    admin = create(:user, account: account, role: :administrator)
    inbox.update!(proactive_alerts: { enabled: true, escalate: false })
    conversation.update!(waiting_since: 5.hours.ago)
    described_class.perform_now(account.id)
    travel 1.minute
    inbox.update!(proactive_alerts: { enabled: true, escalate: true })
    travel 5.hours

    described_class.perform_now(account.id)

    expect(Notification.where(user: agent).count).to eq(1)
    expect(Notification.where(user: admin)).to be_empty
  end

  it 'creates one internal alert for the assignee without a message or a conversation-update automation' do
    expect(Rails.configuration.dispatcher).not_to receive(:dispatch).with(Events::Types::CONVERSATION_UPDATED, anything, anything)

    expect { 2.times { described_class.perform_now(account.id) } }.not_to(change { conversation.messages.count })

    expect(Notification.where(primary_actor: conversation).count).to eq(1)
    expect(Notification.last).to have_attributes(user: agent, notification_type: 'conversation_unanswered',
                                                 meta: { 'level' => 1, 'waiting_minutes' => 180 })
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
    inbox.update!(proactive_alerts: { enabled: true, escalate: false })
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

  it 'uses inbox-local hours across an overnight UTC date boundary' do
    inbox.update!(working_hours_enabled: true, timezone: 'America/Guayaquil')
    inbox.working_hours.find_by!(day_of_week: 3).update!(open_hour: 18, close_hour: 20)
    travel_to Time.utc(2026, 12, 24, 0, 30)

    described_class.perform_now(account.id)

    expect(Notification.where(user: agent).count).to eq(1)
  end

  it 'skips a closed inbox-local weekday even when UTC is already the next day' do
    inbox.update!(working_hours_enabled: true, timezone: 'America/Guayaquil')
    inbox.working_hours.find_by!(day_of_week: 3).update!(closed_all_day: true)
    travel_to Time.utc(2026, 12, 24, 0, 30)

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'uses DST in the inbox timezone independently of the account timezone' do
    account.update!(reporting_timezone: 'Asia/Tokyo')
    inbox.update!(working_hours_enabled: true, timezone: 'America/New_York')
    travel_to Time.utc(2026, 7, 8, 13, 30)
    conversation.update!(waiting_since: 3.hours.ago)

    described_class.perform_now(account.id)

    expect(Notification.where(user: agent).count).to eq(1)
  end

  it 'defers outside the inbox schedule and alerts once when it opens' do
    inbox.update!(working_hours_enabled: true, timezone: 'America/Guayaquil')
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

  it 'does not process disabled inboxes or suspended accounts' do
    inbox.update!(proactive_alerts: { enabled: false })
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
    inbox.update!(proactive_alerts: { enabled: true })
    account.update!(status: :suspended)
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'ignores the former account setting and keeps new inboxes off' do
    account.update!(settings: { proactive_alerts: { enabled: true } })
    inbox.update!(proactive_alerts: {})

    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
  end

  it 'warns at thirty minutes and escalates at twice that inbox threshold' do
    admin = create(:user, account: account, role: :administrator)
    inbox.update!(proactive_alerts: { enabled: true, unanswered_minutes: 30 })
    conversation.update!(waiting_since: 40.minutes.ago)
    described_class.perform_now(account.id)
    expect(Notification.where(user: admin)).to be_empty
    expect(Notification.where(user: agent).sole.meta['waiting_minutes']).to eq(40)

    travel 20.minutes do
      2.times { described_class.perform_now(account.id) }
    end
    expect(Notification.where(user: agent).count).to eq(1)
    expect(Notification.where(user: admin).sole.meta['level']).to eq(2)
  end

  it 'uses two independent inbox schedules and timezones in the same account' do
    inbox.update!(working_hours_enabled: true, timezone: 'America/Guayaquil')
    other_inbox = create(:inbox, account: account, working_hours_enabled: true, timezone: 'America/Los_Angeles',
                                 proactive_alerts: { enabled: true })
    switched_on_long_ago(other_inbox)
    other_inbox.working_hours.find_by!(day_of_week: 3).update!(open_hour: 8, close_hour: 12)
    other_agent = create(:user, account: account, role: :agent)
    create(:inbox_member, inbox: other_inbox, user: other_agent)
    other = create(:conversation, account: account, inbox: other_inbox, assignee: other_agent)
    create(:message, conversation: other, account: account, sender: other.contact, message_type: :incoming)
    other.update!(waiting_since: 6.hours.ago)
    conversation.update!(waiting_since: Time.utc(2026, 12, 23, 12))

    travel_to Time.utc(2026, 12, 23, 14, 30)
    described_class.perform_now(account.id)
    expect(Notification.where(user: agent).count).to eq(1)
    expect(Notification.where(user: other_agent)).to be_empty

    travel_to Time.utc(2026, 12, 23, 16)
    2.times { described_class.perform_now(account.id) }
    expect(Notification.where(user: agent).count).to eq(1)
    expect(Notification.where(user: other_agent).count).to eq(1)
  end

  it 'alerts at any time if the inbox has no active working hours' do
    inbox.update!(timezone: 'Pacific/Auckland', working_hours_enabled: false)
    travel_to Time.utc(2026, 12, 27, 3)

    2.times { described_class.perform_now(account.id) }

    expect(Notification.where(user: agent).count).to eq(1)
  end

  it 'reads the destination inbox settings after a conversation moves, without repeating the same case' do
    inbox.update!(proactive_alerts: { enabled: false })
    destination = create(:inbox, account: account, proactive_alerts: { enabled: true, unanswered_minutes: 30 })
    switched_on_long_ago(destination)
    destination_agent = create(:user, account: account, role: :agent)
    create(:inbox_member, inbox: destination, user: destination_agent)
    conversation.update!(assignee: nil)
    expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)

    conversation.update!(inbox: destination)
    2.times { described_class.perform_now(account.id) }
    expect(Notification.where(user: agent)).to be_empty
    expect(Notification.where(user: destination_agent).count).to eq(1)

    inbox.update!(proactive_alerts: { enabled: true })
    conversation.update!(inbox: inbox)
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

    it 'leaves the window warning as the latest alert, the one kept when older duplicates are removed' do
      described_class.perform_now(account.id)

      expect(Notification.where(user: agent).order(:id).pluck(:notification_type)).to eq(%w[conversation_unanswered whatsapp_window_closing])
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
      web_inbox = create(:inbox, account: account, proactive_alerts: { enabled: true })
      switched_on_long_ago(web_inbox)
      conversation.update!(inbox: web_inbox)

      described_class.perform_now(account.id)

      expect(Notification.whatsapp_window_closing).to be_empty
    end

    it 'defers until opening only if the WhatsApp window has not expired' do
      inbox.update!(working_hours_enabled: true, timezone: 'America/Guayaquil')
      conversation.messages.last.update!(created_at: Time.utc(2026, 12, 22, 14, 30))
      travel_to Time.utc(2026, 12, 23, 13, 30)
      expect { described_class.perform_now(account.id) }.not_to change(Notification, :count)
      travel_to Time.utc(2026, 12, 23, 14)
      2.times { described_class.perform_now(account.id) }
      expect(Notification.whatsapp_window_closing.count).to eq(1)
    end

    it 'does not deliver a queued window warning if it expired before opening' do
      inbox.update!(working_hours_enabled: true, timezone: 'America/Guayaquil')
      conversation.messages.last.update!(created_at: Time.utc(2026, 12, 22, 13, 30))
      travel_to Time.utc(2026, 12, 23, 13)
      described_class.perform_now(account.id)
      travel_to Time.utc(2026, 12, 23, 14)
      described_class.perform_now(account.id)
      expect(Notification.whatsapp_window_closing).to be_empty
    end
  end

  context 'with Twilio WhatsApp' do
    let(:inbox) { create(:channel_twilio_sms, :whatsapp, account: account).inbox }

    it 'keeps the same window calculation and deduplication without sending a customer message' do
      conversation.messages.last.update!(created_at: 23.hours.ago)

      expect { 2.times { described_class.perform_now(account.id) } }.not_to(change { conversation.messages.count })
      expect(Notification.whatsapp_window_closing.sole.user).to eq(agent)
    end
  end
end

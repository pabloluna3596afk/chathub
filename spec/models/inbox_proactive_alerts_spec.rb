require 'rails_helper'

RSpec.describe Inbox do
  it 'keeps alerts off by default for a newly created inbox' do
    inbox = create(:inbox)
    expect(inbox.proactive_alert_settings).to eq('enabled' => false, 'unanswered_minutes' => 120, 'escalate' => true)
  end

  it 'validates settings on model writes that do not go through the controller' do
    inbox = build(:inbox, proactive_alerts: { unanswered_minutes: 45 })
    expect(inbox).not_to be_valid
    expect(inbox.errors[:proactive_alerts]).to be_present
  end

  it 'remembers when each alert was switched on, keeps it through other changes and never exposes it' do
    freeze_time
    inbox = create(:inbox, proactive_alerts: { enabled: true })
    started = Time.current
    travel 1.day
    inbox.update!(proactive_alerts: { enabled: true, unanswered_minutes: 30 })
    expect(inbox.reload.proactive_alert_active_since('enabled')).to eq(started)
    expect(inbox.proactive_alert_settings.keys).to match_array(%w[enabled unanswered_minutes escalate])

    inbox.update!(proactive_alerts: { enabled: false })
    expect(inbox.proactive_alert_active_since('enabled')).to be_nil
    inbox.update!(proactive_alerts: { enabled: true })
    expect(inbox.reload.proactive_alert_active_since('enabled')).to eq(Time.current)
  end
end

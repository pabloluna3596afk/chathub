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
end

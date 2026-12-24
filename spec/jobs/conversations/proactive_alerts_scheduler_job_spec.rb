require 'rails_helper'

RSpec.describe Conversations::ProactiveAlertsSchedulerJob do
  it 'enqueues each active account once when an inbox explicitly enables alerts' do
    enabled = create(:account)
    create_list(:inbox, 2, account: enabled, proactive_alerts: { enabled: true })
    create(:inbox, proactive_alerts: { enabled: false })
    create(:account, settings: { proactive_alerts: { enabled: true } })
    create(:inbox, account: create(:account, status: :suspended), proactive_alerts: { enabled: true })

    expect { described_class.perform_now }.to have_enqueued_job(Conversations::ProactiveAlertsJob).with(enabled.id).exactly(:once)
  end
end

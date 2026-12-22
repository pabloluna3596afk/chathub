require 'rails_helper'

RSpec.describe Conversations::ProactiveAlertsSchedulerJob do
  it 'enqueues only active accounts that explicitly enable the alerts' do
    enabled = create(:account, settings: { 'proactive_alerts' => { 'enabled' => true } })
    create(:account)
    create(:account, status: :suspended, settings: { 'proactive_alerts' => { 'enabled' => true } })

    expect { described_class.perform_now }.to have_enqueued_job(Conversations::ProactiveAlertsJob).with(enabled.id).exactly(:once)
  end
end

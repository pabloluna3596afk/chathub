require 'rails_helper'
require Rails.root.join 'spec/mailers/administrator_notifications/shared/smtp_config_shared.rb'

RSpec.describe Captain::FailureSpikeJob do
  let(:tracker) { instance_double(ChatwootExceptionTracker, capture_exception: nil) }

  before do
    freeze_time
    Redis::Alfred.delete("captain:failure_spike:#{Time.current.utc.strftime('%Y%m%d%H')}")
    allow(ChatwootExceptionTracker).to receive(:new).and_return(tracker)
  end

  it 'reports when failures reach the threshold' do
    create_list(:conversation_outcome, 10, handoff_reason_category: 'tool_failure', handoff_at: 5.minutes.ago)

    described_class.perform_now

    expect(ChatwootExceptionTracker).to have_received(:new).with(instance_of(Captain::FailureSpikeError))
    expect(tracker).to have_received(:capture_exception).once
  end

  it 'stays silent below it' do
    create_list(:conversation_outcome, 9, handoff_reason_category: 'tool_failure', handoff_at: 5.minutes.ago)
    create(:conversation_outcome, handoff_reason_category: 'tool_failure', handoff_at: 61.minutes.ago)
    create(:conversation_outcome, handoff_reason_category: 'usage_limit', handoff_at: 5.minutes.ago)

    described_class.perform_now

    expect(tracker).not_to have_received(:capture_exception)
  end

  it 'reports once per hour' do
    create_list(:conversation_outcome, 10, handoff_reason_category: 'tool_failure', handoff_at: Time.current)

    2.times { described_class.perform_now }

    expect(tracker).to have_received(:capture_exception).once
    expect(Redis::Alfred.ttl("captain:failure_spike:#{Time.current.utc.strftime('%Y%m%d%H')}")).to be_between(7190, 7200)
  end

  it 'uses the configured installation threshold' do
    create(:installation_config, name: 'CAPTAIN_FAILURE_ALERT_THRESHOLD', value: 1)
    create(:conversation_outcome, handoff_reason_category: 'tool_failure', handoff_at: Time.current)

    described_class.perform_now

    expect(tracker).to have_received(:capture_exception).once
  end

  context 'when one account has repeated failures' do
    let(:account) { create(:account) }
    let(:mail) { instance_double(ActionMailer::MessageDelivery, deliver_later: true) }

    before do
      allow(AdministratorNotifications::AccountNotificationMailer).to receive(:captain_failures_repeated).and_return(mail)
      Redis::Alfred.delete("captain:failure_spike:account:#{account.id}:#{Time.current.utc.strftime('%Y%m%d%H')}")
    end

    it 'emails the account administrators once per hour, not once per failure' do
      create_list(:conversation_outcome, 10, account: account, handoff_reason_category: 'tool_failure', handoff_at: 5.minutes.ago)

      2.times { described_class.perform_now }

      expect(AdministratorNotifications::AccountNotificationMailer).to have_received(:captain_failures_repeated).with(account, 10).once
      expect(mail).to have_received(:deliver_later).once
    end

    it 'stays silent below the threshold' do
      create_list(:conversation_outcome, 9, account: account, handoff_reason_category: 'tool_failure', handoff_at: 5.minutes.ago)

      described_class.perform_now

      expect(AdministratorNotifications::AccountNotificationMailer).not_to have_received(:captain_failures_repeated)
    end

    it 'does not add the failures of other accounts together' do
      create_list(:conversation_outcome, 6, account: account, handoff_reason_category: 'tool_failure', handoff_at: 5.minutes.ago)
      create_list(:conversation_outcome, 6, handoff_reason_category: 'tool_failure', handoff_at: 5.minutes.ago)

      described_class.perform_now

      expect(AdministratorNotifications::AccountNotificationMailer).not_to have_received(:captain_failures_repeated)
    end
  end

  describe 'the administrator email through the real mailer' do
    include_context 'with smtp config'

    around do |example|
      previous_method = ActionMailer::Base.delivery_method
      ActionMailer::Base.delivery_method = :test
      example.run
    ensure
      ActionMailer::Base.delivery_method = previous_method
    end

    {
      'es' => 'Tu agente de IA está fallando al responder',
      'en' => 'Your AI agent is failing to answer'
    }.each do |locale, subject|
      it "is delivered in #{locale}" do
        account = create(:account, locale: locale)
        admin = create(:user, account: account, role: :administrator)

        expect do
          AdministratorNotifications::AccountNotificationMailer.captain_failures_repeated(account, 12).deliver_now
        end.to change { ActionMailer::Base.deliveries.size }.by(1)
        expect(ActionMailer::Base.deliveries.last).to have_attributes(subject: subject, to: include(admin.email))
      end
    end
  end
end

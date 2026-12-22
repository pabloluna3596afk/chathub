require 'rails_helper'

RSpec.describe Conversations::ProactiveAlertsJob, type: :model do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  it 'creates only one notification when two scheduled workers reach the same case' do
    account = create(:account, settings: { 'proactive_alerts' => AccountProactiveAlerts::DEFAULTS.merge(
      'enabled' => true, 'working_days' => (0..6).to_a, 'start_hour' => 0, 'end_hour' => 24
    ) })
    user = create(:user, account: account)
    inbox = create(:inbox, account: account)
    create(:inbox_member, inbox: inbox, user: user)
    conversation = create(:conversation, account: account, inbox: inbox, assignee: user)
    create(:message, conversation: conversation, account: account, sender: conversation.contact, message_type: :incoming)
    conversation.update!(waiting_since: 3.hours.ago)
    ActiveRecord::Base.connection_pool.release_connection
    start = Queue.new
    workers = Array.new(2) do
      Thread.new do
        start.pop
        ActiveRecord::Base.connection_pool.with_connection do
          described_class.perform_now(account.id)
        end
      end
    end
    2.times { start << true }
    workers.each(&:value)

    expect(Notification.where(primary_actor: conversation).count).to eq(1)
    expect(conversation.reload.additional_attributes.fetch(Conversations::ProactiveAlertService::RECEIPTS_KEY).keys).to eq(['unanswered'])
  end
end

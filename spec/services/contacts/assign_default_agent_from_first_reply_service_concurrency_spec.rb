require 'rails_helper'
require 'timeout'

RSpec.describe Contacts::AssignDefaultAgentFromFirstReplyService, :real_redis do
  self.use_transactional_tests = false
  include_context 'with an empty database after the example'

  it 'does not overwrite the winner when two conversations reply using stale contact instances' do
    Redis::Alfred.with do |redis|
      expect(redis.redis).to be_a(Redis)
      expect(redis.ping).to eq('PONG')
    end
    plan = Plan.create!(name: 'Negocio', slug: 'negocio', feature_keys: ['contact_owner'])
    account = create(:account, plan: plan)
    contact = create(:contact, account: account)
    agents = create_list(:user, 2, account: account)
    inbox = create(:inbox, account: account)
    conversations = agents.map { |agent| create(:conversation, account: account, inbox: inbox, contact: contact, assignee: agent) }
    ready = Queue.new
    start = Queue.new
    completed = Queue.new
    workers = conversations.each_with_index.map do |conversation, index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          stale = Conversation.find(conversation.id)
          stale.contact
          message = build(:message, account: account, inbox: stale.inbox, conversation: stale,
                                    sender: agents[index], message_type: :outgoing)
          ready << true
          start.pop
          message.save!
          completed << stale.contact.assigned_agent_id
        end
      end
    end
    Timeout.timeout(15) do
      2.times { ready.pop }
      2.times { start << true }
      workers.each(&:value)
    end
    expect(agents.map(&:id)).to include(contact.reload.assigned_agent_id)
    expect(Array.new(2) { completed.pop }.uniq).to eq([contact.assigned_agent_id])
  ensure
    workers&.each { |worker| worker.kill if worker.alive? }
    workers&.each(&:join)
  end
end

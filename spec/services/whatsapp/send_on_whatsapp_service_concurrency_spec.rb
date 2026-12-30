require 'rails_helper'

RSpec.describe Whatsapp::SendOnWhatsappService, :real_redis do
  self.use_transactional_tests = false

  let(:channel) do
    create(:channel_whatsapp, phone_number: "+5939#{SecureRandom.random_number(100_000_000).to_s.rjust(8, '0')}", sync_templates: false)
  end
  let(:contact_inbox) { create(:contact_inbox, inbox: channel.inbox, source_id: '123456789') }
  let(:conversation) { create(:conversation, account: channel.account, inbox: channel.inbox, contact_inbox: contact_inbox) }
  let(:message) { create(:message, message_type: :outgoing, content: 'Reply', conversation: conversation, account: channel.account) }
  let(:release) { Queue.new }
  let(:workers) { [] }

  before do
    stub_request(:post, 'https://waba.360dialog.io/v1/configs/webhook')
    create(:message, message_type: :incoming, content: 'Question', conversation: conversation, account: channel.account)
    message
    clear_enqueued_jobs
  end

  after do
    release << true
    workers.each(&:join)
  end

  # These committed fixtures need cleanup once; truncating the full schema per example times out on slow disks.
  after(:context) do # rubocop:disable RSpec/BeforeAfterAll
    connection = ActiveRecord::Base.connection
    tables = connection.tables - %w[schema_migrations ar_internal_metadata]
    connection.transaction do
      connection.execute("SET LOCAL statement_timeout = '300s'")
      connection.execute("TRUNCATE TABLE #{tables.map { |table| connection.quote_table_name(table) }.join(', ')} CASCADE")
    end
  end

  it 'delivers once when two real workers start before the provider responds, then accepts the queued retry' do
    entered = Queue.new
    transactions = Queue.new
    delivery = stub_request(:post, 'https://waba.360dialog.io/v1/messages').to_return do
      transactions << ActiveRecord::Base.connection.transaction_open?
      entered << true
      release.pop
      { status: 200, body: { messages: [{ id: 'provider-id' }] }.to_json, headers: { 'content-type' => 'application/json' } }
    end
    workers << Thread.new do
      ActiveRecord::Base.connection_pool.with_connection { SendReplyJob.perform_now(message.id) }
    end
    Timeout.timeout(15) { entered.pop }
    workers << Thread.new do
      ActiveRecord::Base.connection_pool.with_connection { SendReplyJob.perform_now(message.id) }
    end

    # A competing worker must return to the queue without waiting inside provider I/O.
    second_finished = workers.last.join(10)
    release << true
    release << true
    workers.each(&:value)

    expect(second_finished).to be_truthy
    expect(SendReplyJob).to have_been_enqueued.with(message.id).at(a_value > 10.seconds.ago)
    SendReplyJob.perform_now(message.id)
    expect(delivery).to have_been_requested.once
    expect(transactions.pop).to be(false)
    expect(message.reload.source_id).to eq('provider-id')
  end

  it 'reloads a snapshot loaded before another worker completed delivery' do
    delivery = stub_request(:post, 'https://waba.360dialog.io/v1/messages')
               .to_return(status: 200, body: { messages: [{ id: 'provider-id' }] }.to_json,
                          headers: { 'content-type' => 'application/json' })
    snapshot = Message.find(message.id)
    described_class.new(message: message).perform
    described_class.new(message: snapshot).perform

    expect(delivery).to have_been_requested.once
  end

  it 'keeps rescheduling a busy message even after the usual retry budget' do
    lock = Redis::RenewableLock.new(key: "message:delivery:#{message.id}")
    lock.acquire
    job = SendReplyJob.new(message.id)
    job.executions = 100

    expect { job.perform_now }.to have_enqueued_job(SendReplyJob).with(message.id)
  ensure
    lock&.release
  end

  it 'does not add a scheduled retry when the provider outcome is uncertain' do
    stub_request(:post, 'https://waba.360dialog.io/v1/messages').to_timeout

    expect { SendReplyJob.perform_now(message.id) }.to raise_error(Net::OpenTimeout)
    expect(SendReplyJob).not_to have_been_enqueued
    expect(message.reload.source_id).to be_nil
    lock = Redis::RenewableLock.new(key: "message:delivery:#{message.id}")
    expect(lock.acquire).to be_truthy
  ensure
    lock&.release
  end
end

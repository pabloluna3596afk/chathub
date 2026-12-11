require 'rails_helper'
require 'timeout'

RSpec.describe Inbox do
  self.use_transactional_tests = false

  include_context 'with an empty database after the example'

  let!(:account) { create(:account) }
  let!(:other_account) { create(:account, limits: { inboxes: 1 }) }

  before do
    put_account_on_plan(account, max_inboxes: 1)
  end

  it 'admits only one creation for the last slot without blocking another account' do
    account_id = account.id
    created = Queue.new
    release = Queue.new
    second_pid = Queue.new
    first = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        described_class.transaction do
          create(:inbox, account: Account.find(account_id))
          created << true
          release.pop
        end
      end
    end
    Timeout.timeout(10) { created.pop }
    second = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        second_pid << connection.select_value('SELECT pg_backend_pid()')
        create(:inbox, account: Account.find(account_id))
        :created
      rescue CustomExceptions::Inbox::LimitExceeded => e
        e.class.name
      end
    end
    pid = Timeout.timeout(10) { second_pid.pop }
    Timeout.timeout(10) do
      until ActiveRecord::Base.connection.select_value("SELECT EXISTS (SELECT 1 FROM pg_locks WHERE pid = #{Integer(pid)} AND NOT granted)")
        sleep 0.01
      end
    end

    expect(create(:inbox, account: other_account)).to be_persisted
    release << true
    expect(Timeout.timeout(10) { second.value }).to eq('CustomExceptions::Inbox::LimitExceeded')
    first.value
    expect(account.inboxes.count).to eq(1)
    expect(other_account.inboxes.count).to eq(1)
  ensure
    release << true
    [first, second].compact.each do |thread|
      thread.kill if thread.alive?
      thread.join
    end
  end
end

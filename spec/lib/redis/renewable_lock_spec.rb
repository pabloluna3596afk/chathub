require 'rails_helper'

RSpec.describe Redis::RenewableLock, :real_redis do
  let(:key) { "outbound-lease:#{SecureRandom.uuid}" }
  let(:lock) { described_class.new(key: key) }
  let(:competitor) { described_class.new(key: key) }

  after do
    lock.release
    competitor.release
  end

  it 'renews while a worker lives, even beyond the initial expiry' do
    stub_const("#{described_class}::TTL", 1)
    stub_const("#{described_class}::HEARTBEAT_INTERVAL", 0.1)
    expect(lock.acquire).to be_truthy
    sleep 1.3

    expect(competitor.acquire).to be_falsey
    expect { lock.assert_owned! }.not_to raise_error
  end

  it 'allows recovery after the owner process dies without releasing' do
    stub_const("#{described_class}::TTL", 1)
    stub_const("#{described_class}::HEARTBEAT_INTERVAL", 0.1)
    owner = lock
    reader, writer = IO.pipe
    child = fork do
      owner.acquire
      writer.write('1')
      writer.close
      sleep 30
    end
    writer.close
    expect(reader.read(1)).to eq('1')
    expect(competitor.acquire).to be_falsey
    Process.kill('KILL', child)
    Process.wait(child)
    child = nil
    sleep 1.3

    expect(competitor.acquire).to be_truthy
  ensure
    reader&.close
    if child
      Process.kill('KILL', child)
      Process.wait(child)
    end
  end

  it 'never releases another owner after its lease was replaced' do
    lock.acquire
    Redis::Alfred.set(key, 'new-owner', ex: 30)
    expect { lock.assert_owned! }.to raise_error(described_class::Lost)
    lock.release

    expect(Redis::Alfred.get(key)).to eq('new-owner')
  end
end

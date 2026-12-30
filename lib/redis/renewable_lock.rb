class Redis::RenewableLock
  TTL = 10.minutes.to_i
  HEARTBEAT_INTERVAL = TTL / 4.0

  class Lost < StandardError; end
  class Busy < StandardError; end

  def initialize(key:)
    @key = key
    @token = SecureRandom.uuid
    @acquired = false
    @mutex = Mutex.new
    @wake = ConditionVariable.new
  end

  def acquire
    @acquired = Redis::Alfred.set(@key, @token, nx: true, ex: self.class::TTL)
    @heartbeat = Thread.new { heartbeat } if @acquired
    @acquired
  end

  # Check and renew atomically before starting another write. A failed heartbeat
  # permanently invalidates this lease, even if Redis subsequently recovers.
  def assert_owned!
    @mutex.synchronize do
      raise self.class::Lost if @lost || !@acquired || !renew
    end
  rescue StandardError
    @mutex.synchronize { @lost = true }
    raise self.class::Lost
  end

  def release
    return unless @acquired

    @mutex.synchronize do
      @stopped = true
      @wake.broadcast
    end
    @heartbeat.join
    Redis::Alfred.delete_if_equals(@key, @token)
    @acquired = false
  end

  private

  def renew
    Redis::Alfred.with do |conn|
      conn.watch(@key) do
        if conn.get(@key) == @token
          conn.multi { |transaction| transaction.expire(@key, self.class::TTL) }
        else
          conn.unwatch
          false
        end
      end
    end
  end

  def heartbeat
    @mutex.synchronize do
      until @stopped
        @wake.wait(@mutex, self.class::HEARTBEAT_INTERVAL)
        break if @stopped

        unless renew
          @lost = true
          break
        end
      end
    end
  rescue StandardError
    @mutex.synchronize { @lost = true }
  end
end

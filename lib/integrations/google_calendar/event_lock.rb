class Integrations::GoogleCalendar::EventLock
  TTL = 180

  def initialize(account_id:, event_id:)
    @key = format(Redis::RedisKeys::CALENDAR_EVENT_LOCK, account_id: account_id, event_id: event_id)
  end

  def acquire(user)
    observed = Redis::Alfred.get(@key)
    existing = observed.present? ? JSON.parse(observed) : nil
    if existing && same_holder?(existing, user)
      return success(JSON.parse(serialize(user))) if change_if_equals(observed, user)

      return failure(holder)
    end
    return failure(existing) if existing

    payload = serialize(user)
    return success(JSON.parse(payload)) if Redis::Alfred.set(@key, payload, nx: true, ex: TTL)

    failure(holder)
  end

  def heartbeat(user)
    observed = Redis::Alfred.get(@key)
    existing = observed.present? ? JSON.parse(observed) : nil
    return acquire(user) if existing.blank?
    return failure(existing) unless same_holder?(existing, user)

    change_if_equals(observed, user) ? success(JSON.parse(serialize(user))) : failure(holder)
  end

  def release(user)
    observed = Redis::Alfred.get(@key)
    existing = observed.present? ? JSON.parse(observed) : nil
    return true if existing.blank?
    return false unless same_holder?(existing, user)

    !!change_if_equals(observed)
  end

  def holder
    value = Redis::Alfred.get(@key)
    value.present? ? JSON.parse(value) : nil
  end

  private

  def change_if_equals(observed, user = nil)
    Redis::Alfred.with do |conn|
      conn.watch(@key) do
        if conn.get(@key) == observed
          conn.multi do |transaction|
            user ? transaction.set(@key, serialize(user), ex: TTL) : transaction.del(@key)
          end
        else
          conn.unwatch
          false
        end
      end
    end
  end

  # AgentBots (AgentBot bridge) and Users have separate id sequences, so an id alone is not an identity.
  # Locks written before holder_key existed were always taken by a User.
  def holder_key(user)
    "#{user.class.name}:#{user.id}"
  end

  def same_holder?(existing, user)
    (existing['holder_key'] || "User:#{existing['user_id']}") == holder_key(user)
  end

  def serialize(user)
    { user_id: user.id, holder_key: holder_key(user), name: user.name }.to_json
  end

  def success(holder_data)
    { ok: true, holder: holder_data }
  end

  def failure(holder_data)
    { ok: false, holder: holder_data }
  end
end

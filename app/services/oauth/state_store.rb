class Oauth::StateStore
  TTL = 15.minutes

  def self.write(provider, state, context)
    Redis::Alfred.set(key(provider, state), context.to_json, ex: TTL.to_i)
  end

  def self.consume(provider, state)
    return unless state.is_a?(String) && state.present?

    value = Redis::Alfred.with do |connection|
      connection.multi do |transaction|
        transaction.get(key(provider, state))
        transaction.del(key(provider, state))
      end.first
    end
    JSON.parse(value) if value
  end

  def self.key(provider, state)
    "oauth:#{provider}:#{Digest::SHA256.hexdigest(state)}"
  end
  private_class_method :key
end

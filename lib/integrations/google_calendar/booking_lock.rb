class Integrations::GoogleCalendar::BookingLock < Redis::RenewableLock
  TTL = 20
  HEARTBEAT_INTERVAL = TTL / 4.0

  Lost = Class.new(Redis::RenewableLock::Lost)

  def initialize(account_id:, calendar_id:)
    super(key: format(Redis::RedisKeys::CALENDAR_BOOKING_LOCK, account_id: account_id, calendar_id: calendar_id))
  end
end

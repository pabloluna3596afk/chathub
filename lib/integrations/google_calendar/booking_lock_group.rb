class Integrations::GoogleCalendar::BookingLockGroup
  def initialize(account_id:, calendar_ids:)
    @locks = calendar_ids.uniq.sort.map do |id|
      Integrations::GoogleCalendar::BookingLock.new(account_id: account_id, calendar_id: id)
    end
  end

  def acquire
    @locks.all?(&:acquire)
  end

  def assert_owned!
    @locks.each(&:assert_owned!)
  end

  def release
    @locks.reverse_each(&:release)
  end
end

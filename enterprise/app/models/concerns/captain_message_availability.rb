module Concerns::CaptainMessageAvailability
  attr_writer :captain_decision_available

  def dashboard_event_data(data = push_event_data)
    super.merge(captain_decision_available: captain_decision_available?)
  end

  def captain_decision_available?
    return false if content_attributes['deleted']
    return @captain_decision_available unless @captain_decision_available.nil?

    captain_decisions.exists?
  end
end

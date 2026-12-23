class CustomExceptions::OpenOpportunityExists < StandardError
  attr_reader :opportunity_id

  def initialize(opportunity_id)
    @opportunity_id = opportunity_id
    super('open_opportunity_exists')
  end
end

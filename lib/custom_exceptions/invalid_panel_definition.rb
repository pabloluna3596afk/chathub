class CustomExceptions::InvalidPanelDefinition < StandardError
  attr_reader :errors

  def initialize(errors)
    @errors = errors
    super('Invalid panel definition')
  end
end

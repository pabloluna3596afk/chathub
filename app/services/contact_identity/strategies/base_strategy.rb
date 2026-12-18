class ContactIdentity::Strategies::BaseStrategy
  attr_reader :channel, :identifier, :params

  def initialize(channel:, identifier:, params:)
    @channel = channel
    @identifier = identifier
    @params = params
  end

  def presented?
    raise NotImplementedError, "#{self.class} must implement #presented?"
  end

  def verify
    raise NotImplementedError, "#{self.class} must implement #verify"
  end
end

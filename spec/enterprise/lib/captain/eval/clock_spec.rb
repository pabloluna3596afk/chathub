require 'rails_helper'

RSpec.describe Captain::Eval::Clock do
  it 'freezes the time at the start, moves only forward and gives the real time back' do
    clock = described_class.new('2030-01-14T12:00:00-05:00')
    clock.run do
      expect(Time.current).to eq(Time.iso8601('2030-01-14T12:00:00-05:00'))
      clock.to(clock.now + 2.hours)
      clock.to(clock.now - 1.hour)
      expect(Time.current).to eq(Time.iso8601('2030-01-14T14:00:00-05:00'))
      clock.tick
      expect(Time.current).to eq(Time.iso8601('2030-01-14T14:00:01-05:00'))
    end
    expect(Time.current.year).to be < 2030
  end
end

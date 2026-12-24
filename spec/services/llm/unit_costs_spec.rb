require 'rails_helper'

RSpec.describe Llm::UnitCosts do
  describe '.audio_units' do
    it 'charges one action per started 30 seconds' do
      expect([0, 1, 10, 30, 31, 60, 61, 90, 300].map { |seconds| described_class.audio_units(seconds) }).to eq([1, 1, 1, 1, 2, 2, 3, 3, 10])
    end
  end
end

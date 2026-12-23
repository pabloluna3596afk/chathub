require 'rails_helper'

RSpec.describe Llm::UnitCosts do
  describe '.audio_review_units' do
    it 'charges one action per started minute at the approved review tariff' do
      expect([0, 1, 59, 60, 61, 120, 121].map { |seconds| described_class.audio_review_units(seconds) }).to eq([1, 1, 1, 1, 2, 2, 3])
    end

    it 'charges one action when the transcript already exists, regardless of duration' do
      expect(described_class.audio_review_units(7200, transcribed: true)).to eq(1)
    end

    it 'preserves the existing transcription-only tariff' do
      expect(described_class.audio_units(61)).to eq(6)
    end
  end
end

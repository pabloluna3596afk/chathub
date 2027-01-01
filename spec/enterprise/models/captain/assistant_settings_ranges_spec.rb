require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# VALORES.md: each numeric setting is tried at its minimum, factory value, maximum and just outside the range.
RSpec.describe Captain::Assistant, 'setting ranges' do
  let(:account) { create(:account).tap { |record| record.enable_features!(:captain_integration, :captain_integration_v2) } }

  def assistant_with(config)
    build(:captain_assistant, account: account, config: config)
  end

  def valid_with?(config)
    assistant_with(config).valid?
  end

  describe 'reply_delay_seconds (0 s min, 6 s factory, 30 s max)' do
    it 'uses 6 s when nothing is set' do
      expect(assistant_with({}).reply_delay_seconds).to eq(6)
    end

    it 'accepts 0, 6 and 30 and rejects -1, 31, a decimal and text' do
      [0, 6, 30].each do |value|
        expect(valid_with?('reply_delay_seconds' => value)).to be(true), "#{value} should be valid"
      end
      [-1, 31, 6.5, '6', nil].each do |value|
        expect(valid_with?('reply_delay_seconds' => value)).to be(false), "#{value.inspect} should be invalid"
      end
    end
  end

  describe 'max_replies_per_conversation (0 = no cap, 20 factory, 9 999 max)' do
    it 'accepts 0, 1, 20 and 9999 and rejects 10000, a negative number and text' do
      [0, 1, 20, 9999, '9999'].each do |value|
        expect(valid_with?('max_replies_per_conversation' => value)).to be(true), "#{value} should be valid"
      end
      [10_000, -1, 'abc', '1.5'].each do |value|
        expect(valid_with?('max_replies_per_conversation' => value)).to be(false), "#{value} should be invalid"
      end
    end
  end

  describe 'description (1 to 500 characters)' do
    it 'accepts 1 and 500 characters and rejects 0 and 501' do
      [1, 500].each { |size| expect(build(:captain_assistant, account: account, description: 'a' * size)).to be_valid }
      [0, 501].each { |size| expect(build(:captain_assistant, account: account, description: 'a' * size)).not_to be_valid }
    end
  end

  describe 'follow-up (first nudge 5 to 1440 min, nudges 0 to 2, close 5 to 1440 min)' do
    def followup(values) = { 'auto_resolve_after' => 1440, 'followup' => values }

    it 'accepts the minimum, the factory value and the maximum of each number' do
      [{ 'inactivity_after_minutes' => 5 }, { 'inactivity_after_minutes' => 30 }, { 'inactivity_after_minutes' => 1439 },
       { 'max_nudges' => 0 }, { 'max_nudges' => 1 }, { 'max_nudges' => 2 },
       { 'close_after_minutes' => 5 }, { 'close_after_minutes' => 120 }, { 'close_after_minutes' => 1440 }].each do |values|
        expect(valid_with?(followup(values))).to be(true), "#{values} should be valid"
      end
    end

    it 'rejects the value just outside each range and text' do
      [{ 'inactivity_after_minutes' => 4 }, { 'inactivity_after_minutes' => 1441 }, { 'inactivity_after_minutes' => 'pronto' },
       { 'max_nudges' => 3 }, { 'max_nudges' => -1 },
       { 'close_after_minutes' => 4 }, { 'close_after_minutes' => 1441 }].each do |values|
        expect(valid_with?(followup(values))).to be(false), "#{values} should be invalid"
      end
    end

    it 'does not let the first nudge come after the close time' do
      expect(valid_with?('auto_resolve_after' => 30, 'followup' => { 'inactivity_after_minutes' => 30 })).to be(false)
    end
  end

  describe 'appointments (duration 5 to 240 min, notice 0 to 7 days, window 1 to 90 days, reminder 1 to 168 h)' do
    def appointments(values) = { 'appointments' => { 'enabled' => false }.merge(values) }

    it 'accepts the minimum, the factory value and the maximum' do
      [{ 'slot_duration_minutes' => 5 }, { 'slot_duration_minutes' => 30 }, { 'slot_duration_minutes' => 240 },
       { 'min_notice_minutes' => 0 }, { 'min_notice_minutes' => 60 }, { 'min_notice_minutes' => 10_080 },
       { 'booking_window_days' => 1 }, { 'booking_window_days' => 14 }, { 'booking_window_days' => 90 },
       { 'reminder_1' => { 'enabled' => true, 'hours_before' => 1 } },
       { 'reminder_1' => { 'enabled' => true, 'hours_before' => 168 } }].each do |values|
        expect(valid_with?(appointments(values))).to be(true), "#{values} should be valid"
      end
    end

    it 'rejects the value just outside each range' do
      [{ 'slot_duration_minutes' => 4 }, { 'slot_duration_minutes' => 241 },
       { 'min_notice_minutes' => -1 }, { 'min_notice_minutes' => 10_081 },
       { 'booking_window_days' => 0 }, { 'booking_window_days' => 91 },
       { 'reminder_1' => { 'enabled' => true, 'hours_before' => 0 } },
       { 'reminder_2' => { 'enabled' => true, 'hours_before' => 169 } }].each do |values|
        expect(valid_with?(appointments(values))).to be(false), "#{values} should be invalid"
      end
    end
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

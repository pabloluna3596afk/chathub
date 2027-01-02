require 'rails_helper'

RSpec.describe Captain::Assistant, '#upcoming_days' do
  let(:account) { create(:account, locale: 'es') }
  let(:assistant) { create(:captain_assistant, account: account) }

  it 'lists today and the next seven days with weekday and date in the business time zone' do
    travel_to(Time.zone.parse('2030-01-15T11:00:00-05:00')) do
      days = assistant.send(:upcoming_days, 'America/Guayaquil').split('; ')

      expect(days.first).to eq('hoy martes 15 de enero')
      expect(days.second).to eq('mañana miércoles 16 de enero')
      expect(days.size).to eq(8)
      expect(days.last).to eq('martes 22 de enero')
    end
  end

  it 'uses the business time zone for the date, not the server one' do
    travel_to(Time.utc(2030, 1, 16, 2, 0)) do # still Tuesday 15 at 21:00 in Guayaquil
      expect(assistant.send(:upcoming_days, 'America/Guayaquil')).to start_with('hoy martes 15 de enero')
    end
  end
end

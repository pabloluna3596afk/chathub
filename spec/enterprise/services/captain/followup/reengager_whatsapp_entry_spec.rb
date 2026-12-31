require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# the re-engagement template for a customer who went quiet, from the WhatsApp webhook.
RSpec.describe Captain::Followup::Reengager, 'from the WhatsApp webhook' do
  include_context 'with a quiet WhatsApp customer closed by the follow-up'

  it 'the quiet customer gets one nudge, is closed, and gets one template the next day, never a second' do
    expect(gx_conversation).to be_resolved
    next_midday
    tick(1.minute)
    tick(1.hour)
    tick(2.days)

    expect(template_sends.size).to eq(1)
    expect(template_sends.first[:raw].dig('template', 'name')).to eq('volver_a_hablar')
  end

  context 'when the assistant has no permission for paid templates' do
    let(:permission) { false }

    it 'sends no template, leaves one private note and does not try again' do
      next_midday
      tick(1.minute)
      tick(1.day)

      expect(template_sends).to be_empty
      note = I18n.t('captain.followup.reengagement_paid_off', locale: 'es', assistant: gx_assistant.name)
      expect(gx_conversation.messages.where(private: true, content: note).count).to eq(1)
    end
  end

  it 'sends nothing at night, even a day later' do
    zone = Integrations::GoogleCalendar::Timezone.for(gx_account)
    travel_to(26.hours.from_now.in_time_zone(zone).change(hour: 3))
    tick(1.minute)

    expect(template_sends).to be_empty
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

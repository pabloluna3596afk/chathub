require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# The re-engagement template for a customer who went quiet, from the WhatsApp webhook when the customer is busy elsewhere.
RSpec.describe Captain::Followup::Reengager, 'from the WhatsApp webhook when the customer is busy elsewhere' do
  include_context 'with a quiet WhatsApp customer closed by the follow-up'

  it 'does not write to a customer who has another open chat' do
    create(:conversation, account: gx_account, inbox: gx_inbox, contact: gx_conversation.contact, status: :open)
    next_midday
    tick(1.minute)

    expect(template_sends).to be_empty
  end

  it 'does not write to a customer a person is attending in another chat' do
    agent = create(:user, account: gx_account)
    create(:conversation, account: gx_account, inbox: gx_inbox, contact: gx_conversation.contact, status: :open, assignee: agent)
    next_midday
    tick(1.minute)

    expect(template_sends).to be_empty
  end

  it 'does not write to a customer who has an appointment booked' do
    connection = create(:calendar_connection, account: gx_account)
    create(:calendar_event, calendar_connection: connection, contact: gx_conversation.contact, start_at: 3.days.from_now,
                            appointment_status: 'confirmed')
    next_midday
    tick(1.minute)

    expect(template_sends).to be_empty
  end

  it 'records the skip with its reason' do
    quiet = gx_conversation
    create(:conversation, account: gx_account, inbox: gx_inbox, contact: quiet.contact, status: :pending)
    next_midday
    tick(1.minute)
    outcome = quiet.reload.additional_attributes.dig('captain_followup', 'reengagement')

    expect(outcome).to include('status' => 'skipped', 'reason' => 'customer_busy')
    expect(template_sends).to be_empty
  end

  it 'still writes to a customer whose only appointment already happened' do
    connection = create(:calendar_connection, account: gx_account)
    create(:calendar_event, calendar_connection: connection, contact: gx_conversation.contact, start_at: 2.days.ago,
                            appointment_status: 'confirmed')
    next_midday
    tick(1.minute)

    expect(template_sends.size).to eq(1)
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat

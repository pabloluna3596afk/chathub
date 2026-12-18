require 'rails_helper'

RSpec.describe DataExports::Conversations::Measurements do
  let(:account) { create(:account) }
  let(:conversation) do
    create(:conversation, account: account, custom_attributes: { resolution_time_seconds: 'Custom value', conversation_id: 'Own key' })
  end
  let(:at) { Time.current.change(usec: 0) }

  it 'keeps report metrics separate from custom fields and chooses the last resolution and first response' do
    create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute', attribute_key: 'resolution_time_seconds',
                                         attribute_display_type: 'text')
    create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute', attribute_key: 'conversation_id',
                                         attribute_display_type: 'text')
    create(:reporting_event, account: account, conversation: conversation, inbox: conversation.inbox, name: :conversation_resolved,
                             event_start_time: at - 1.hour, event_end_time: at - 30.minutes, value: 1800)
    create(:reporting_event, account: account, conversation: conversation, inbox: conversation.inbox, name: :conversation_resolved,
                             event_start_time: at - 10.minutes, event_end_time: at, value: 600)
    create(:reporting_event, account: account, conversation: conversation, inbox: conversation.inbox, name: :first_response,
                             event_start_time: at - 2.hours, event_end_time: at - 1.hour, value: 90)
    create(:reporting_event, account: account, conversation: conversation, inbox: conversation.inbox, name: :first_response,
                             event_start_time: at - 30.minutes, event_end_time: at - 10.minutes, value: 120)
    columns = %w[display_id conversation_id resolution_time_seconds
                 metrics:resolution_time_seconds metrics:last_resolved_at metrics:first_response_time_seconds]
    values = DataExports::Conversations::Rows.new(account: account, columns: columns).for_batch([conversation]).sole
    expect(values).to eq([conversation.display_id, 'Own key', 'Custom value', 600, at.utc.iso8601(6), 90])
  end

  it 'does not substitute a custom attribute for a missing metric and averages only the selected conversations' do
    create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute', attribute_key: 'resolution_time_seconds',
                                         attribute_display_type: 'text')
    [10, 30].each do |value|
      create(:reporting_event, account: account, conversation: conversation, inbox: conversation.inbox, name: :reply_time, value: value)
    end
    create(:reporting_event, account: account, name: :reply_time, value: 999)
    columns = %w[display_id resolution_time_seconds metrics:resolution_time_seconds metrics:avg_next_response_time_seconds]
    values = DataExports::Conversations::Rows.new(account: account, columns: columns).for_batch([conversation]).sole
    expect(values).to eq([conversation.display_id, 'Custom value', nil, 20.0])
  end
end

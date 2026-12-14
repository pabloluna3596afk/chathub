require 'rails_helper'

RSpec.describe Reports::PanelWidgetRunner do
  let(:account) { create(:account, reporting_timezone: 'America/Guayaquil') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:panel) { build(:saved_report_panel, account: account, created_by: admin) }
  let(:widget) { { id: 'first', type: 'metric', source: 'preset', metric: 'avg_first_response_time', date_basis: 'event' } }
  let(:start) { Time.utc(2026, 3, 2, 5) }
  let(:finish) { Time.utc(2026, 3, 9, 5) }
  let(:runner) { described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'America/Guayaquil') }

  it 'includes a response in the window even when the conversation is older' do
    conversation = create(:conversation, account: account, inbox: inbox, created_at: start - 30.days)
    create(:reporting_event, account: account, inbox: inbox, conversation: conversation, created_at: start, value: 45)
    expect(runner.calculate(start, finish)).to include(value: 45, samples: 1, state: 'ready')
  end

  it 'includes events after the window for a cohort without a hidden second cut' do
    conversation = create(:conversation, account: account, inbox: inbox, created_at: start)
    create(:reporting_event, account: account, inbox: inbox, conversation: conversation, created_at: finish + 1.day, value: 90)
    widget[:date_basis] = 'conversation_created'
    expect(runner.calculate(start, finish)).to include(value: 90, samples: 1)
    widget[:type] = 'chart'
    chart = described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'America/Guayaquil')
    points = chart.calculate(start, finish)[:points]
    expect(points.find { |point| point[:count] == 1 }).to include(value: 90, timestamp: start.to_i)
  end

  it 'distinguishes no measurements from a true zero and preserves business hour duration selection' do
    expect(runner.calculate(start, finish)).to include(value: nil, samples: 0, state: 'empty')
    conversation = create(:conversation, account: account, inbox: inbox)
    create(:reporting_event, account: account, inbox: inbox, conversation: conversation, created_at: start, value: 0, value_in_business_hours: 5)
    expect(described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'UTC').calculate(start, finish))
      .to include(value: 0, samples: 1, state: 'ready')
    panel.business_hours = true
    business = described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'UTC')
    expect(business.calculate(start, finish)[:value]).to eq(5)
  end

  it 'counts contacts and their attributes once, by contact creation rather than conversation creation' do
    create(:custom_attribute_definition, account: account, attribute_key: 'amount', attribute_model: 'contact_attribute',
                                         attribute_display_type: 'number')
    contact = create(:contact, account: account, created_at: start, custom_attributes: { amount: 25 })
    2.times { create(:conversation, account: account, inbox: inbox, contact: contact, created_at: start) }
    widget.merge!(source: 'aggregation', aggregation_entity: 'contacts', aggregation_op: 'sum', aggregation_field: 'ca:amount',
                  date_basis: 'contact_created')
    expect(runner.calculate(start, finish)).to include(value: 25, samples: 1)
  end

  it 'uses a valid custom date for selection and series, excluding null dates with a count' do
    create(:conversation, account: account, inbox: inbox, created_at: start - 1.year, custom_attributes: { date: '2026-03-03' })
    create(:conversation, account: account, inbox: inbox, created_at: start)
    widget.merge!(metric: 'conversations_count', date_basis: 'attribute', date_attribute: 'ca:date')
    expect(runner.calculate(start, finish)).to include(value: 1, excluded_dates: 1)
    widget[:type] = 'chart'
    chart = described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'America/Guayaquil')
    points = chart.calculate(start, finish)[:points]
    expect(points.sum { |point| point[:value] }).to eq(1)
  end

  it 'declares exact totals and shown-row totals beyond the 100 conversation and 200 contact caps' do
    # Bulk fixtures keep this boundary check focused on table reads rather than callbacks.
    # rubocop:disable Rails/SkipsModelValidations
    prototype = create(:conversation, account: account, inbox: inbox, created_at: start)
    contacts = Contact.insert_all!(Array.new(200) do |index|
      { account_id: account.id, name: "Contact #{index}", created_at: start, updated_at: start }
    end)
    records = contacts.rows.flatten.each_with_index.map do |id, index|
      prototype.attributes.slice(*Conversation.column_names).except('id', 'uuid').merge('uuid' => SecureRandom.uuid,
                                                                                        'display_id' => index + 2, 'contact_id' => id)
    end
    Conversation.insert_all!(records)
    # rubocop:enable Rails/SkipsModelValidations
    widget.merge!(type: 'table', table_kind: 'conversations', columns: ['id'], date_basis: 'conversation_created')
    result = runner.calculate(start, finish)
    expect(result).to include(shown_count: 100, total_count: 201, truncated: true, total_known: true, totals_scope: 'shown_rows')
    widget.merge!(table_kind: 'contacts', columns: ['name'])
    contacts_runner = described_class.new(panel: panel, widget: widget, account: account, user: admin, timezone: 'UTC')
    expect(contacts_runner.calculate(start, finish)).to include(shown_count: 200, total_count: 201, explored_limit: 4000, truncated: true)
  end
end

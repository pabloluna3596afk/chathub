require 'rails_helper'

RSpec.describe 'Report accuracy across a local month boundary', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:other_inbox) { create(:inbox, account: account) }
  let(:since_time) { Time.utc(2026, 1, 31, 5) }
  let(:until_time) { Time.utc(2026, 2, 2, 5) }
  let(:query) { { type: 'account', since: since_time.to_i.to_s, until: until_time.to_i.to_s, timezone_offset: -5 } }
  let(:headers) { admin.create_new_auth_token }
  let(:expected_summary) do
    { 'conversations_count' => 3, 'incoming_messages_count' => 4, 'outgoing_messages_count' => 4,
      'avg_first_response_time' => 120, 'avg_resolution_time' => 180, 'resolutions_count' => 3, 'reply_time' => 40 }
  end

  before do
    travel_to(Time.utc(2026, 2, 3, 12))
    account.enable_features!('report_export')
    conversations = [since_time, since_time + 1.day - 1.second, since_time + 1.day].map.with_index do |time, index|
      create(:conversation, account: account, inbox: index == 2 ? other_inbox : inbox,
                            assignee: index == 2 ? admin : agent, created_at: time)
    end
    message_types = %i[incoming outgoing]
    conversations.each_with_index do |conversation, index|
      (index.zero? ? 2 : 1).times do
        message_types.each do |message_type|
          create(:message, account: account, inbox: conversation.inbox, conversation: conversation,
                           message_type: message_type, sender: message_type == :outgoing ? conversation.assignee : conversation.contact,
                           created_at: conversation.created_at)
        end
      end
    end
    [since_time - 1.second, until_time].each do |time|
      conversation = create(:conversation, account: account, inbox: inbox, assignee: agent, created_at: time)
      create(:message, account: account, conversation: conversation, message_type: :outgoing, created_at: time)
    end
    account.reporting_events.delete_all
    { conversation_resolved: [60, 180, 300], first_response: [60, 180], reply_time: [20, 60] }.each do |name, values|
      values.each_with_index do |value, index|
        create(:reporting_event, account: account, inbox: inbox, user: agent, conversation: conversations[index % 2],
                                 name: name, value: value, created_at: since_time + 1.hour + index.minutes)
      end
    end
  end

  it 'returns every summary number, counting repeat resolutions as events' do
    get "/api/v2/accounts/#{account.id}/reports/summary", params: query, headers: headers

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include(expected_summary)
  end

  it 'groups conversations on the Guayaquil day across January and February' do
    get "/api/v2/accounts/#{account.id}/reports",
        params: query.merge(metric: 'conversations_count', group_by: 'day'), headers: headers

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to contain_exactly(
      include('timestamp' => since_time.to_i, 'value' => 2),
      include('timestamp' => (since_time + 1.day).to_i, 'value' => 1)
    )
  end

  it 'redistributes the same conversations when the account switches to UTC without changing the total' do
    account.update!(reporting_timezone: 'Etc/UTC')
    get "/api/v2/accounts/#{account.id}/reports",
        params: query.merge(metric: 'conversations_count', group_by: 'day'), headers: headers

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to contain_exactly(
      include('timestamp' => Time.utc(2026, 1, 31).to_i, 'value' => 1),
      include('timestamp' => Time.utc(2026, 2, 1).to_i, 'value' => 2),
      include('timestamp' => Time.utc(2026, 2, 2).to_i, 'value' => 0)
    )
  end

  it 'groups the same conversations into local calendar months' do
    get "/api/v2/accounts/#{account.id}/reports",
        params: query.merge(metric: 'conversations_count', group_by: 'month'), headers: headers

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to contain_exactly(
      include('timestamp' => Time.utc(2026, 1, 1, 5).to_i, 'value' => 2),
      include('timestamp' => Time.utc(2026, 2, 1, 5).to_i, 'value' => 1)
    )
  end

  %w[inbox agent].each do |dimension|
    it "keeps every summary number inside the selected #{dimension}" do
      id = dimension == 'inbox' ? inbox.id : agent.id
      get "/api/v2/accounts/#{account.id}/reports/summary", params: query.merge(type: dimension, id: id), headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include(expected_summary.merge(
                                                'conversations_count' => 2, 'incoming_messages_count' => dimension == 'agent' ? 0 : 3,
                                                'outgoing_messages_count' => 3
                                              ))
    end
  end

  it 'exports the same seven summary numbers as CSV' do
    get "/api/v2/accounts/#{account.id}/reports/conversations_summary.csv", params: query, headers: headers

    expect(response).to have_http_status(:ok)
    expect(CSV.parse(response.body).reject(&:empty?).last).to eq(['3', '4', '4', '2 minutes', '3 minutes', '3', '40 seconds'])
  end

  it 'exports the same summary numbers as XLSX cells' do
    get "/api/v2/accounts/#{account.id}/reports/conversations_summary.csv",
        params: query.merge(export_format: 'xlsx'), headers: headers

    expect(response).to have_http_status(:ok)
    xml = Nokogiri::XML(xlsx_xml(response.body)[:sheets])
    rows = xml.remove_namespaces!.xpath('//sheetData/row').map { |row| row.xpath('.//t | .//v').map(&:text) }
    expect(rows.last).to eq(['3', '4', '4', '2 minutes', '3 minutes', '3', '40 seconds'])
  end
end

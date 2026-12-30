require 'rails_helper'

RSpec.describe 'Conversation calendar events API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }
  let(:url) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/calendar_events" }

  before { allow(Integrations::GoogleCalendar::EventService).to receive(:refresh_upcoming_invitations) }

  it 'denies an inaccessible conversation before refreshing invitations' do
    get url, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body['error']).to eq('You are not authorized to do this action')
    expect(Integrations::GoogleCalendar::EventService).not_to have_received(:refresh_upcoming_invitations)
  end

  it 'allows an agent with access to the conversation' do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    get url, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload']).to eq([])
    expect(Integrations::GoogleCalendar::EventService).to have_received(:refresh_upcoming_invitations)
  end

  describe 'an appointment whose calendar no longer exists' do
    let(:connection) do
      CalendarConnection.create!(account: account, provider: 'google', email: 'agenda@example.com', refresh_token: 'refresh',
                                 access_token: 'access', access_token_expires_at: 1.hour.from_now)
    end
    let(:admin) { create(:user, account: account, role: :administrator) }

    before do
      CalendarConnectionCalendar.create!(account: account, calendar_connection: connection, external_id: 'cal-1', summary: 'Main', is_enabled: true)
      create(:inbox_member, inbox: conversation.inbox, user: agent)
      { 'healthy' => 'cal-1', 'orphan' => 'removed-calendar' }.each_with_index do |(id, calendar), index|
        start_at = Time.zone.parse('2030-01-15T10:00:00-05:00') + index.days
        connection.calendar_events.create!(account: account, external_calendar_id: calendar, google_event_id: id, summary: id, start_at: start_at,
                                           end_at: start_at + 30.minutes, contact: conversation.contact, conversation: conversation)
      end
    end

    [:agent, :admin].each do |role|
      it "lists it read-only for the #{role} without breaking the list" do
        get url, headers: public_send(role).create_new_auth_token

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body['payload'].to_h { |row| [row['id'], row['read_only']] }).to eq('healthy' => false, 'orphan' => true)
      end
    end
  end

  it 'does not resolve a conversation from another account' do
    other = create(:account)
    get "/api/v1/accounts/#{other.id}/conversations/#{conversation.display_id}/calendar_events", headers: agent.create_new_auth_token

    expect(response).to have_http_status(:unauthorized)
    expect(Integrations::GoogleCalendar::EventService).not_to have_received(:refresh_upcoming_invitations)
  end
end

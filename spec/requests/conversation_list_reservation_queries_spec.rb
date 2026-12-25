require 'rails_helper'

RSpec.describe 'Conversation list reservation queries', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let!(:conversations) { create_list(:conversation, 4, account: account, inbox: inbox) }
  let!(:reservation) do
    ContactOwnerRouting.create!(conversation: conversations.first, inbox_id: inbox.id, owner_id: admin.id,
                                token: SecureRandom.uuid, state: 'reserved', expires_at: 5.minutes.from_now)
  end

  it 'loads reservations in one query and preserves both reserved and unreserved conversations' do
    headers = admin.create_new_auth_token
    queries = []
    callback = lambda do |*args|
      payload = ActiveSupport::Notifications::Event.new(*args).payload
      queries << payload[:name] unless payload[:cached]
    end

    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
      get "/api/v1/accounts/#{account.id}/conversations", params: { status: 'open', assignee_type: 'all' }, headers: headers, as: :json
    end

    expect(response).to have_http_status(:ok)
    payload = response.parsed_body.dig('data', 'payload')
    expect(payload.pluck('id')).to match_array(conversations.map(&:display_id))
    reserved = payload.find { |row| row['id'] == conversations.first.display_id }
    expect(reserved['contact_owner_reservation']).to eq('owner_id' => admin.id, 'expires_at' => reservation.expires_at.iso8601)
    expect(payload.reject { |row| row['id'] == reserved['id'] }.pluck('contact_owner_reservation')).to all(be_nil)
    expect(queries.count('ContactOwnerRouting Load')).to eq(1)
  end
end

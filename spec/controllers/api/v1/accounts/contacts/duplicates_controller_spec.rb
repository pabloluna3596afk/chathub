require 'rails_helper'

RSpec.describe 'Contact duplicate suggestions API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Daniela Rivera') }
  let(:path) { "/api/v1/accounts/#{account.id}/contacts/#{contact.id}/duplicates" }

  it 'requires authentication' do
    get path

    expect(response).to have_http_status(:unauthorized)
  end

  it 'returns only visible identities without activity, conversations or hidden counts' do
    account.update!(settings: { agent_contact_visibility: 'inbox' })
    contact.update!(assigned_agent: agent)
    visible = create(:contact, account: account, name: contact.name, assigned_agent: agent)
    hidden = create(:contact, account: account, name: contact.name)
    create(:conversation, account: account, contact: hidden)
    create(:contact, name: contact.name)

    get path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.keys).to eq(['payload'])
    expected = visible.slice(:id, :name, :email, :phone_number, :document_number).merge('can_merge' => true)
    expect(response.parsed_body['payload']).to eq([expected])
  end

  it 'does not allow suggestions from an inaccessible source contact' do
    account.update!(settings: { agent_contact_visibility: 'inbox' })
    create(:conversation, account: account, contact: contact)

    get path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
  end

  it 'does not allow a source contact from another account' do
    other = create(:contact)

    get "/api/v1/accounts/#{account.id}/contacts/#{other.id}/duplicates", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
  end

  it 'returns suggestions and merge eligibility for team-only access' do
    team = create(:team, account: account)
    create(:team_member, team: team, user: agent)
    candidate = create(:contact, account: account, name: contact.name)
    create(:conversation, account: account, team: team, contact: contact)
    create(:conversation, account: account, team: team, contact: candidate)

    get path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload'].pluck('id')).to eq([candidate.id])
    expect(response.parsed_body['payload'].first['can_merge']).to be(true)
  end

  it 'limits visible matches to twenty with a constant query count as candidate volume grows' do
    headers = agent.create_new_auth_token
    contact
    get path, headers: headers, as: :json
    query_counts = []
    policy_counts = []
    candidate_ids = []
    checks = 0
    allow(ContactPolicy).to receive(:new).and_wrap_original do |original, *arguments|
      checks += 1
      original.call(*arguments)
    end

    [1, 64].each do |additional|
      candidate_ids.concat(create_list(:contact, additional, account: account, name: contact.name).map(&:id))
      queries = []
      checks = 0
      subscriber = lambda do |_name, _start, _finish, _id, payload|
        queries << payload[:sql] if payload[:name] != 'SCHEMA' && payload[:sql].match?(/\ASELECT/i)
      end
      ActiveSupport::Notifications.subscribed(subscriber, 'sql.active_record') do
        get path, headers: headers, as: :json
      end

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].pluck('id')).to eq(candidate_ids.first(20))
      expect(response.parsed_body['payload'].pluck('can_merge')).to all(be(true))
      query_counts << queries.length
      policy_counts << checks
    end

    expect(query_counts.last).to eq(query_counts.first)
    expect(policy_counts).to eq([1, 1])
    RSpec.configuration.reporter.message("Duplicate suggestions SELECTs: #{query_counts.join(' / ')} for 1 / 65 matches (limit 20)")
  end
end

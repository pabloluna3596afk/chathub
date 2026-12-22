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
    visible = create(:contact, account: account, name: contact.name)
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
    create(:conversation, account: account, contact: contact)

    get path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
  end

  it 'does not allow a source contact from another account' do
    other = create(:contact)

    get "/api/v1/accounts/#{account.id}/contacts/#{other.id}/duplicates", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
  end
end

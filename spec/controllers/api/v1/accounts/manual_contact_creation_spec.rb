require 'rails_helper'

RSpec.describe 'Manual contact creation', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }

  it 'rejects a name with only social data' do
    post "/api/v1/accounts/#{account.id}/contacts", headers: headers,
                                                    params: { name: 'Ana', additional_attributes: { social_telegram_user_name: '@ana' } }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.contacts.count).to eq(0)
  end

  it 'rejects an identifier without a name' do
    post "/api/v1/accounts/#{account.id}/contacts", headers: headers, params: { phone_number: '+593987001122' }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'creates a document-only lead visible with crm_v2' do
    account.enable_features!('crm_v2')
    post "/api/v1/accounts/#{account.id}/contacts", headers: headers, params: { name: 'Ana', document_number: 'D-1234' }, as: :json
    expect(response).to have_http_status(:ok)
    contact = account.contacts.find_by!(document_number: 'D-1234')
    expect(contact).to be_lead
    get "/api/v1/accounts/#{account.id}/contacts", headers: headers
    expect(response.parsed_body.fetch('payload').pluck('id')).to include(contact.id)
  end

  it 'allows an existing contact without identifiers to be edited' do
    contact = create(:contact, account: account, name: '.', email: nil, phone_number: nil, identifier: nil, document_number: nil)
    patch "/api/v1/accounts/#{account.id}/contacts/#{contact.id}", headers: headers, params: { name: '🌸' }, as: :json
    expect(response).to have_http_status(:ok)
    expect(contact.reload.name).to eq('🌸')
  end

  it 'keeps visitor creation without identifying fields available to channel paths' do
    contact = account.contacts.create!(name: '🌸')
    expect(contact).to be_persisted
    expect(contact).to be_visitor
  end
end

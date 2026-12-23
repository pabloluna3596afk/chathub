require 'rails_helper'

RSpec.describe 'Manual contact creation', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }

  it 'rejects a name with only social data' do
    post "/api/v1/accounts/#{account.id}/contacts", headers: headers,
                                                    params: { manual_creation: true, name: 'Ana',
                                                              additional_attributes: { social_telegram_user_name: '@ana' } }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.contacts.count).to eq(0)
  end

  it 'rejects an identifier without a name' do
    post "/api/v1/accounts/#{account.id}/contacts", headers: headers, params: { manual_creation: true, phone_number: '+593987001122' }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'creates a document-only lead visible with crm_v2' do
    account.enable_features!('crm_v2')
    post "/api/v1/accounts/#{account.id}/contacts", headers: headers,
                                                    params: { manual_creation: true, name: 'Ana', document_number: 'D-1234' }, as: :json
    expect(response).to have_http_status(:ok)
    contact = account.contacts.find_by!(document_number: 'D-1234')
    expect(contact).to be_lead
    get "/api/v1/accounts/#{account.id}/contacts", headers: headers
    expect(response.parsed_body.fetch('payload').pluck('id')).to include(contact.id)
  end

  [{ name: 'Ana', identifier: 'external-id' }, { name: 'Ana' }, { phone_number: '+593987001122' }].each do |attributes|
    it "preserves API token creation with #{attributes.keys.join(', ')}" do
      post "/api/v1/accounts/#{account.id}/contacts", headers: { api_access_token: admin.access_token.token }, params: attributes, as: :json
      expect(response).to have_http_status(:ok)
      expect(account.contacts.sole).to be_visitor if attributes == { name: 'Ana' }
    end
  end

  it 'accepts an external identifier during manual creation' do
    post "/api/v1/accounts/#{account.id}/contacts", headers: headers,
                                                    params: { manual_creation: true, name: 'Ana', identifier: 'external-id' }, as: :json
    expect(response).to have_http_status(:ok)
    expect(account.contacts.sole).to be_lead
  end

  it 'rejects nonbreaking whitespace as a manual name or identifier' do
    [{ name: "\u00a0", identifier: 'external-id' }, { name: 'Ana', document_number: "\u00a0" }].each do |attributes|
      post "/api/v1/accounts/#{account.id}/contacts", headers: headers, params: attributes.merge(manual_creation: true), as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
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

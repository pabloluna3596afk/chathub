require 'rails_helper'

# The general search and the contacts list must find the same person with the same data.
RSpec.describe 'Person search parity', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let!(:person) do
    create(:contact, account: account, name: 'José Núñez', email: 'jose.n@example.com', phone_number: '+573001234567',
                     identifier: 'CRM-778', document_number: 'DOC-4455', additional_attributes: { company_name: 'Compañía Andina' })
  end
  let!(:visitor) { create(:contact, account: account, name: 'Visitante Núñez') }

  before do
    create(:contact, account: account, name: 'Pedro Gómez', email: 'pedro@example.com', phone_number: '+573119999999')
    create(:contact, account: create(:account), name: 'José Núñez', phone_number: '+573001234567')
  end

  def ids(path, query, extra = {})
    get "/api/v1/accounts/#{account.id}/#{path}", params: { q: query }.merge(extra), headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    payload = response.parsed_body['payload']
    (payload.is_a?(Hash) ? payload['contacts'] : payload).pluck('id')
  end

  [
    'jose', 'JOSÉ NUNEZ', 'jose.n@EXAMPLE', '+573001234567', '573001234567', '300 123 4567', '+57 300 123-4567', '0300 1234567',
    'crm-778', 'doc-4455', 'compania andina'
  ].each do |query|
    it "finds the person by #{query} in both" do
      expect(ids('search/contacts', query)).to eq([person.id])
      expect(ids('contacts/search', query)).to eq([person.id])
    end
  end

  it 'finds visitors who only left a name in both' do
    expect(ids('search/contacts', 'nunez')).to contain_exactly(person.id, visitor.id)
    expect(ids('contacts/search', 'nunez')).to contain_exactly(person.id, visitor.id)
  end

  it 'keeps the label when searching inside it' do
    person.update_labels(['vip'])

    expect(ids('contacts/search', 'example.com', labels: ['vip'])).to eq([person.id])
  end

  it 'only shows conversations of the inboxes the agent belongs to' do
    own_inbox = create(:inbox, account: account)
    create(:inbox_member, user: agent, inbox: own_inbox)
    own = create(:conversation, account: account, inbox: own_inbox, contact: person)
    create(:conversation, account: account, inbox: create(:inbox, account: account), contact: person)

    get "/api/v1/accounts/#{account.id}/search/conversations", params: { q: 'jose nunez' },
                                                               headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body['payload']['conversations'].pluck('id')).to eq([own.display_id])
  end
end

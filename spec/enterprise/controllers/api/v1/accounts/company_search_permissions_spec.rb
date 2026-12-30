require 'rails_helper'

RSpec.describe 'Company search contact permissions', type: :request do
  let(:account) { create(:account, settings: { agent_contact_visibility: visibility }) }
  let(:user) { create(:user, account: account, role: role) }
  let(:headers) { user.create_new_auth_token }
  let!(:company) { create(:company, account: account, name: 'Sol Fast', domain: 'solfast.test') }
  let!(:hidden_company) { create(:company, account: account, name: 'Sol Private', domain: 'private.test') }
  let!(:empty_company) { create(:company, account: account, name: 'Other Company') }
  let!(:other_account_company) { create(:company, name: 'Sol Outside') }
  let(:inbox) { create(:inbox, account: account) }

  before do
    account.enable_features!(:companies)
    create(:inbox_member, inbox: inbox, user: user)
    assigned = create(:contact, account: account, company: company, assigned_agent: user)
    create(:contact_inbox, inbox: inbox, contact: assigned)
    create(:conversation, account: account, inbox: inbox, contact: assigned)
    channel_contact = create(:contact, account: account, company: company)
    create(:contact_inbox, inbox: inbox, contact: channel_contact)
    conversation_contact = create(:contact, account: account, company: company)
    create(:conversation, account: account, inbox: inbox, contact: conversation_contact)
    create(:contact, account: account, company: company, assigned_agent: user)
    create(:contact, account: account, company: company)
    create_list(:contact, 6, account: account, company: hidden_company)
  end

  shared_examples 'company search and counts' do
    it 'searches by name with filtered and unfiltered company totals and visible contact counts' do
      get "/api/v1/accounts/#{account.id}/companies/search", headers: headers, params: { q: 'SOL', sort: '-contacts_count' }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch('meta')).to include('total_count' => 2, 'unfiltered_count' => 3)
      payload = response.parsed_body.fetch('payload')
      expect(payload.pluck('id')).to eq(expected_order)
      expect(payload.pluck('id')).not_to include(other_account_company.id)
      expect(payload.to_h { |item| [item.fetch('id'), item.fetch('contacts_count')] }).to eq(expected_counts)
    end

    it 'searches by domain without counting companies from another account' do
      get "/api/v1/accounts/#{account.id}/companies/search", headers: headers, params: { q: 'solfast.test' }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch('meta')).to include('total_count' => 1, 'unfiltered_count' => 3)
      expect(response.parsed_body.fetch('payload').pluck('id')).to eq([company.id])
      expect(response.parsed_body.fetch('payload').first.fetch('contacts_count')).to eq(expected_counts.fetch(company.id))
    end

    it 'keeps the unfiltered total when no companies match' do
      get "/api/v1/accounts/#{account.id}/companies/search", headers: headers, params: { q: 'missing' }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch('meta')).to include('total_count' => 0, 'unfiltered_count' => 3)
      expect(response.parsed_body.fetch('payload')).to be_empty
    end

    it 'paginates matching companies while preserving both totals' do
      create_list(:company, 25, account: account, name: 'Sol Page')

      get "/api/v1/accounts/#{account.id}/companies/search", headers: headers, params: { q: 'Sol', page: 2, sort: 'name' }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch('meta')).to include('total_count' => 27, 'unfiltered_count' => 28)
      expect(response.parsed_body.fetch('payload').size).to eq(2)
    end

    it 'lists and orders companies by the same visible counts in both directions' do
      %w[contacts_count -contacts_count].each do |sort|
        get "/api/v1/accounts/#{account.id}/companies", headers: headers, params: { sort: sort }

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.fetch('meta')).to include('total_count' => 3, 'unfiltered_count' => 3)
        payload = response.parsed_body.fetch('payload')
        counts = [0, *expected_counts.values].sort
        expect(payload.pluck('contacts_count')).to eq(sort.start_with?('-') ? counts.reverse : counts)
        expect(payload.to_h { |item| [item.fetch('id'), item.fetch('contacts_count')] }).to eq(expected_counts.merge(empty_company.id => 0))
      end
    end
  end

  context 'with an administrator and restricted agent settings' do
    let(:role) { :administrator }
    let(:visibility) { 'inbox' }
    let(:expected_counts) { { company.id => 5, hidden_company.id => 6 } }
    let(:expected_order) { [hidden_company.id, company.id] }

    it_behaves_like 'company search and counts'
  end

  context 'with an agent who can see all contacts' do
    let(:role) { :agent }
    let(:visibility) { 'all' }
    let(:expected_counts) { { company.id => 5, hidden_company.id => 6 } }
    let(:expected_order) { [hidden_company.id, company.id] }

    it_behaves_like 'company search and counts'
  end

  context 'with an agent limited to their inboxes and assigned contacts' do
    let(:role) { :agent }
    let(:visibility) { 'inbox' }
    let(:expected_counts) { { company.id => 4, hidden_company.id => 0 } }
    let(:expected_order) { [company.id, hidden_company.id] }

    it_behaves_like 'company search and counts'
  end
end

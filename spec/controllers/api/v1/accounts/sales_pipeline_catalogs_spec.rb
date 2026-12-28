require 'rails_helper'

RSpec.describe 'Sales pipeline catalogs', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other_account) { create(:account) }
  let(:path) { "/api/v1/accounts/#{account.id}/#{collection}" }
  let(:record) { model.create!(account: account, name: 'Existing') }
  let(:foreign_record) { model.create!(account: other_account, name: 'Private') }

  before { account.enable_features!('sales_pipeline') }

  shared_examples 'an account sales catalog' do
    [:get, :post, :patch, :delete].each do |verb|
      it "rejects unauthenticated #{verb}" do
        target = [:patch, :delete].include?(verb) ? "#{path}/#{record.id}" : path
        public_send(verb, target, params: { name: 'Changed' }, as: :json)
        expect(response).to have_http_status(:unauthorized)
      end

      it "rejects #{verb} when the flag is off and preserves data" do
        account.disable_features!('sales_pipeline')
        target = [:patch, :delete].include?(verb) ? "#{path}/#{record.id}" : path
        count = model.count
        public_send(verb, target, params: { name: 'Changed' }, headers: admin.create_new_auth_token, as: :json)
        expect(response).to have_http_status(:forbidden)
        expect(response.parsed_body['error']).to eq('Feature not enabled')
        expect(model.count).to eq(count)
      end
    end

    [:post, :patch, :delete].each do |verb|
      it "forbids agent #{verb}" do
        target = [:patch, :delete].include?(verb) ? "#{path}/#{record.id}" : path
        public_send(verb, target, params: { name: 'Changed' }, headers: agent.create_new_auth_token, as: :json)
        expect(response).to have_http_status(:forbidden)
      end
    end

    [:patch, :delete].each do |verb|
      it "isolates foreign records for #{verb}" do
        public_send(verb, "#{path}/#{foreign_record.id}", params: { name: 'Changed' }, headers: admin.create_new_auth_token, as: :json)
        expect(response).to have_http_status(:not_found)
        expect(foreign_record.reload.name).to eq('Private')
      end

      it "validates malformed path IDs before fetching #{verb} records" do
        record
        ["#{record.id}suffix", '0', '-1', '1.5'].each do |invalid_id|
          public_send(verb, "#{path}/#{invalid_id}", params: { name: 'Changed' }, headers: admin.create_new_auth_token, as: :json)
          expect(response).to have_http_status(:unprocessable_entity), "path ID #{invalid_id.inspect}"
          expect(record.reload.name).to eq('Existing')
        end

        public_send(verb, "#{path}/#{record.id}", params: { name: 'Valid' }, headers: admin.create_new_auth_token, as: :json)
        expect(response).to have_http_status(:ok)
      end
    end

    it 'lets agents read the entire account catalog in stable order' do
      first = model.create!(account: account, name: 'First', position: 1)
      last = model.create!(account: account, name: 'Last', position: 10)
      foreign_record
      get path, headers: agent.create_new_auth_token
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.pluck('id')).to eq([first.id, last.id])
    end

    it 'forbids access by a user outside the account' do
      outsider = create(:user, account: other_account, role: :administrator)
      get path, headers: outsider.create_new_auth_token
      expect(response).to have_http_status(:unauthorized)
    end

    it 'creates without accepting account or internal attributes' do
      post path, params: { name: 'New', account_id: other_account.id, kind: 'won', system_key: 'won', position: -4 },
                 headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:created)
      created = model.find(response.parsed_body['id'])
      expect(created.account_id).to eq(account.id)
      expect(created.position).to be_positive
      expect(created.kind).to eq('open') if created.is_a?(PipelineStage)
    end

    it 'updates a catalog name' do
      patch "#{path}/#{record.id}", params: { name: 'Updated' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(record.reload.name).to eq('Updated')
    end

    it 'deletes an unused record' do
      delete "#{path}/#{record.id}", headers: admin.create_new_auth_token
      expect(response).to have_http_status(:ok)
      expect(model.where(id: record.id, **(model == OpportunityLostReason ? { archived_at: nil } : {}))).to be_empty
    end

    [nil, 42, [], {}].each do |name|
      it "rejects a name with invalid type #{name.inspect}" do
        post path, params: { name: name }, headers: admin.create_new_auth_token, as: :json
        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    it 'rejects case-insensitive duplicate names within the account' do
      record
      post path, params: { name: 'EXISTING' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to include('error' => 'catalog_name_taken', 'attributes' => ['name'])
      expect(response.parsed_body['message']).to be_present
    end

    it 'rejects renaming to a name already held by another record with a stable error code' do
      model.create!(account: account, name: 'Taken')
      patch "#{path}/#{record.id}", params: { name: 'TAKEN' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to include('error' => 'catalog_name_taken', 'attributes' => ['name'])
      expect(record.reload.name).to eq('Existing')
    end

    it 'allows the same name in separate accounts' do
      foreign_record
      post path, params: { name: 'Private' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:created)
    end

    it 'rejects a blank name' do
      post path, params: { name: ' ' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe 'pipeline stages' do
    let(:model) { PipelineStage }
    let(:collection) { 'pipeline_stages' }

    it_behaves_like 'an account sales catalog'

    ['4', 1.5, {}, [], false, 0, 91].each do |days|
      it "rejects invalid stale days #{days.inspect}" do
        post path, params: { name: 'Stage', stale_after_days: days }, headers: admin.create_new_auth_token, as: :json
        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    it 'updates color and clears stale days' do
      record.update!(stale_after_days: 3)
      patch "#{path}/#{record.id}", params: { color: 'iris', stale_after_days: nil }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(record.reload).to have_attributes(color: 'iris', stale_after_days: nil)
    end

    it 'rejects invalid colors' do
      post path, params: { name: 'Stage', color: '#ffffff' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'preserves system stages' do
      record.update!(system_key: 'new')
      delete "#{path}/#{record.id}", headers: admin.create_new_auth_token
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq('system_stage')
    end

    it 'limits open stages and still allows editing the seventh' do
      7.times { |index| model.create!(account: account, name: "Stage #{index}") }
      post path, params: { name: 'Eighth' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      patch "#{path}/#{account.pipeline_stages.first.id}", params: { name: 'Renamed' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  describe 'lost reasons' do
    let(:model) { OpportunityLostReason }
    let(:collection) { 'opportunity_lost_reasons' }

    it_behaves_like 'an account sales catalog'

    it 'excludes archived reasons unless explicitly requested' do
      record.update!(archived_at: Time.current)
      get path, headers: agent.create_new_auth_token
      expect(response.parsed_body).to eq([])
      get path, params: { include_archived: 'true' }, headers: agent.create_new_auth_token
      expect(response.parsed_body).to contain_exactly(include('id' => record.id, 'archived' => true))
    end

    it 'archives a deleted reason even without sales, since one may be closing with it' do
      delete "#{path}/#{record.id}", headers: admin.create_new_auth_token

      expect(response).to have_http_status(:ok)
      expect(record.reload.archived_at).to be_present
    end

    it 'brings an archived reason back when it is added again' do
      record.update!(archived_at: 1.day.ago)

      post path, params: { name: record.name.upcase }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to include('id' => record.id, 'archived' => false)
    end

    it 'rejects malformed include_archived' do
      get path, params: { include_archived: ['true'] }, headers: agent.create_new_auth_token
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'limits active reasons to twenty' do
      20.times { |index| model.create!(account: account, name: "Reason #{index}") }
      post path, params: { name: 'Twenty-first' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end
end

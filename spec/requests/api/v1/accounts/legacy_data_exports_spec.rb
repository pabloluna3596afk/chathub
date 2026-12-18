require 'rails_helper'

RSpec.describe 'Legacy data export admission', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }

  before { account.enable_features!('customer_data_export') }

  %w[contacts conversations].each do |resource|
    context "when exporting #{resource}" do
      it 'preserves the successful response and records the requesting user' do
        post "/api/v1/accounts/#{account.id}/#{resource}/export", headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:ok)
        expect(account.data_exports.sole).to have_attributes(data_type: resource, initiated_by_id: admin.id, status: 'pending')
      end

      it 'uses capacity shared with another requester without exposing their history' do
        other = create(:user, account: account, role: :administrator)
        2.times { DataExports::Admission.new(account).create!(requester: other, type: 'contacts', options: { column_names: ['name'] }) }

        post "/api/v1/accounts/#{account.id}/#{resource}/export", headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:conflict)
        expect(response.parsed_body).to include('code' => 'export_limit_reached')
        expect(response.parsed_body).not_to have_key('payload')
        expect(account.data_exports.where(initiated_by: admin)).to be_empty
      end

      it 'rejects unknown options before admitting an export' do
        post "/api/v1/accounts/#{account.id}/#{resource}/export", headers: admin.create_new_auth_token,
                                                                  params: { invalid_option: true }, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(account.data_exports).to be_empty
      end

      it 'rejects a JSON array instead of silently exporting all records' do
        post "/api/v1/accounts/#{account.id}/#{resource}/export", headers: admin.create_new_auth_token, params: [], as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(account.data_exports).to be_empty
      end
    end
  end
end

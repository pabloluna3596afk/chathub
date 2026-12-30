require 'rails_helper'

RSpec.describe 'Filter condition key types', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }

  invalid_keys = [
    { attribute_key: ['status'] },
    { filter_operator: ['equal_to'] },
    { custom_attribute_type: ['conversation_attribute'] }
  ]

  %w[conversations contacts].each do |resource|
    invalid_keys.each do |invalid_key|
      it "returns 422 for a non-string #{invalid_key.keys.first} in #{resource} filters" do
        condition = if resource == 'contacts'
                      { attribute_key: 'email', filter_operator: 'equal_to', values: ['person@example.com'] }
                    else
                      { attribute_key: 'status', filter_operator: 'equal_to', values: ['open'] }
                    end

        post "/api/v1/accounts/#{account.id}/#{resource}/filter", params: { payload: [condition.merge(invalid_key)] },
                                                                  headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end
  end
end

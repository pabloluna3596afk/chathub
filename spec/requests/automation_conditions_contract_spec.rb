require 'rails_helper'

RSpec.describe 'Automation condition request contract', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:rule) { create(:automation_rule, account: account) }
  let(:url) { "/api/v1/accounts/#{account.id}/automation_rules" }
  let(:payload) do
    { name: 'Contract rule', event_name: 'conversation_created', conditions: [],
      actions: [{ action_name: 'add_label', action_params: ['contract'] }] }
  end

  operations = %i[create update lint]
  [[], 42, true, false, 'status'].each do |condition|
    operations.each do |operation|
      it "returns a condition error for #{condition.inspect} on #{operation}" do
        original_conditions = rule.conditions
        original_count = account.automation_rules.count
        params = payload.merge(conditions: [condition])
        headers = administrator.create_new_auth_token

        case operation
        when :create then post url, params: params, headers: headers, as: :json
        when :update then patch "#{url}/#{rule.id}", params: params, headers: headers, as: :json
        when :lint then post "#{url}/lint", params: params, headers: headers, as: :json
        end

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body.dig('error', 'conditions')).to eq(['must be an array of objects'])
        expect(rule.reload.conditions).to eq(original_conditions)
        expect(account.automation_rules.count).to eq(original_count)
      end
    end
  end

  [42, true, 'status', { attribute_key: 'status' }, nil].each do |conditions|
    it "rejects a non-array conditions value #{conditions.inspect}" do
      post url, params: payload.merge(conditions: conditions), headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body.dig('error', 'conditions')).to eq(['must be an array of objects'])
    end
  end

  it 'accepts an empty array and an omitted conditions key' do
    [payload, payload.except(:conditions)].each do |params|
      post url, params: params, headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(account.automation_rules.last.conditions).to eq([])
    end
  end

  it 'preserves validation errors for object conditions' do
    conditions = [{ attribute_key: ['status'], filter_operator: 'equal_to', values: ['open'] }]
    post url, params: payload.merge(conditions: conditions), headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body.dig('error', 'conditions')).to eq(['Condition 0: Condition keys must be strings.'])
  end

  %i[agent administrator].each do |role|
    it "keeps authorization before condition validation for a foreign #{role}" do
      user = create(:user, account: create(:account), role: role)
      post url, params: payload.merge(conditions: [42]), headers: user.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end
end

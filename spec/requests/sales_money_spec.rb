require 'rails_helper'

RSpec.describe 'Sales money', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:path) { "/api/v1/accounts/#{account.id}/opportunities" }
  let(:stage) { account.pipeline_stages.find_by!(system_key: 'new') }
  let(:sale) { create(:opportunity, account: account, pipeline_stage: stage, amount: 10) }

  before do
    account.enable_features!('sales_pipeline')
    Pipelines::ActivateService.new(account: account).perform
  end

  it 'rejects negative, excessive, fractional-cent and malformed amounts without changing the sale' do
    [-0.01, 10_000_000, 0.001, '25.50', [], {}].each do |amount|
      patch "#{path}/#{sale.id}", params: { amount: amount }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity), "accepted #{amount.inspect}"
      expect(sale.reload.amount).to eq(10)
    end
  end

  it 'preserves cents at the maximum amount, accepts zero and clears an unknown amount' do
    [9_999_999.99, 0, nil].each do |amount|
      patch "#{path}/#{sale.id}", params: { amount: amount }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(sale.reload.amount).to eq(amount.nil? ? nil : BigDecimal(amount.to_s))
      expect(sale.currency).to eq('USD')
    end
    expect(sale.update(currency: 'EUR')).to be(false)
  end

  it 'sums all rows beyond the first board page with exact cents and excludes another account' do
    26.times { create(:opportunity, account: account, pipeline_stage: stage, amount: 0.01) }
    create(:opportunity, account: account, pipeline_stage: stage, amount: nil)
    create(:opportunity, amount: 999)

    get "#{path}/board", headers: admin.create_new_auth_token

    expect(response).to have_http_status(:ok)
    column = response.parsed_body.fetch('stages').find { |item| item.fetch('id') == stage.id }
    expect(column).to include('count' => 27, 'amount_total' => '0.26')
    expect(column.fetch('opportunities').size).to eq(25)
  end
end

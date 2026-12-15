require 'rails_helper'
require Rails.root.join('db/migrate/20261214140000_include_shopify_in_gratis_plan')

RSpec.describe IncludeShopifyInGratisPlan, type: :model do
  it 'adds only Shopify to Gratis without changing billing, limits or other plans' do
    gratis = Plan.create!(name: 'Gratis', slug: 'gratis', feature_keys: ['macros'])
    paid = Plan.create!(name: 'Paid', slug: 'paid', price_monthly: 19, feature_keys: ['automations'])
    original = gratis.attributes.except('feature_keys', 'updated_at')
    paid_original = paid.attributes

    2.times { described_class.new.migrate(:up) }
    expect(gratis.reload.feature_keys).to eq(%w[macros shopify_integration])
    expect(gratis.attributes.except('feature_keys', 'updated_at')).to eq(original)
    expect(paid.reload.attributes).to eq(paid_original)

    2.times { described_class.new.migrate(:down) }
    expect(gratis.reload.feature_keys).to eq(['macros'])
    expect(paid.reload.attributes).to eq(paid_original)
  end
end

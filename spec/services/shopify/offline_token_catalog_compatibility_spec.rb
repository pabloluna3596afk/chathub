require 'rails_helper'

RSpec.describe Shopify::OfflineToken do
  it 'keeps existing order access available without product permissions' do
    hook = build(:integrations_hook, :shopify, access_token: 'offline-order-token',
                                               settings: { 'scope' => Shopify::IntegrationHelper::REQUIRED_SCOPES.join(',') },
                                               shopify_token_metadata: { 'access_token_expires_at' => 1.hour.from_now.to_i })
    expect(described_class.new(hook: hook).access_token).to eq('offline-order-token')
  end
end

require 'rails_helper'

RSpec.describe Shopify::NoticeEligibility do
  let(:account) { create(:account) }
  let(:hook) do
    build(:integrations_hook, :shopify, account: account, settings: {
            'scope' => Shopify::IntegrationHelper::REQUIRED_SCOPES.join(','), 'installation_generation' => 'g'
          })
  end
  let(:delivery) do
    instance_double(Shopify::NoticeDelivery, hook: hook, generation: 'g', occurred_at: Time.current, test?: false, event: 'order_created')
  end
  let(:setting) { instance_double(Shopify::NoticeSetting, enabled?: true, template: { 'name' => 'order' }) }
  let(:contact) { build(:contact, account: account, phone_number: '+593991234567') }
  let(:consent) do
    instance_double(Shopify::NoticeConsent, granted?: true, redacted?: false, generation: 'g', contact: contact,
                                            evidence: { phone_number: contact.phone_number }.to_json)
  end

  before do
    account.enable_features!('shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
  end

  it 'keeps order notices eligible without read_products or read_inventory' do
    expect(described_class.new(delivery, setting, consent).reason).to be_nil
  end

  it 'still rejects an installation missing an existing order scope' do
    hook.settings['scope'] = 'read_customers,read_orders'
    expect(described_class.new(delivery, setting, consent).reason).to eq('missing_scopes')
  end
end

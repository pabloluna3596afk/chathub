require 'rails_helper'

RSpec.describe Shopify::CustomerPrivacy do
  let(:generation) { SecureRandom.uuid }
  let(:hook) { create(:integrations_hook, :shopify, settings: { installation_generation: generation }) }
  let(:contact) { create(:contact, account: hook.account, email: 'shopper@example.com') }
  let(:selection) { { 'id' => 'gid://shopify/Customer/123', 'shop' => hook.reference_id, 'generation' => generation } }
  let(:service) { described_class.new(hook: hook, payload: { 'customer' => { 'id' => 123 } }, generation: generation) }

  around do |example|
    key = ActiveRecord::Encryption::Key.new(Digest::SHA256.digest('shopify-privacy-test'))
    ActiveRecord::Encryption.with_encryption_context(key_provider: ActiveRecord::Encryption::KeyProvider.new([key])) { example.run }
  end

  before { contact.update!(shopify_customer: selection) }

  it 'includes the linked contact in the customer data export' do
    export = service.export
    data = JSON.parse(Shopify::PrivacyExport.find(export.fetch(:export_id)).data)

    expect(data.fetch('linked_contact_ids')).to eq([contact.id])
  end

  it 'removes a redacted customer selection without changing another customer selection' do
    other = create(:contact, account: hook.account)
    other.update!(shopify_customer: selection.merge('id' => 'gid://shopify/Customer/124'))
    service.redact

    expect(contact.reload.shopify_customer).to be_nil
    expect(other.reload.shopify_customer).to be_present
  end

  it 'does not clear a selection made in a newer installation' do
    new_generation = SecureRandom.uuid
    hook.update!(settings: { installation_generation: new_generation })
    contact.update!(shopify_customer: selection.merge('generation' => new_generation))
    service.redact_shop

    expect(contact.reload.shopify_customer).to be_present
  end

  it 'removes the installation selections during shop redaction' do
    service.redact_shop

    expect(contact.reload.shopify_customer).to be_nil
  end
end

require 'rails_helper'

RSpec.describe Shopify::CustomerSelection do
  let(:generation) { SecureRandom.uuid }
  let(:hook) { create(:integrations_hook, :shopify, settings: { installation_generation: generation }) }
  let(:contact) { create(:contact, account: hook.account, email: 'shopper@example.test') }
  let(:customer_id) { 'gid://shopify/Customer/123' }
  let(:selection) { { 'id' => customer_id, 'shop' => hook.reference_id, 'generation' => generation } }
  let(:customer) do
    { 'id' => customer_id, 'email' => contact.email, 'phone' => nil,
      'orders' => { 'nodes' => [], 'pageInfo' => { 'hasNextPage' => false, 'endCursor' => nil } } }
  end
  let(:response) { Struct.new(:body).new({ 'data' => { 'customers' => { 'nodes' => [customer] } } }) }
  let(:client) { instance_double(ShopifyAPI::Clients::Graphql::Admin) }
  let(:lookup) { Shopify::OrderLookup.new(hook: hook, contact: contact, customer_id: customer_id, remember_customer: true) }
  let(:privacy) { Shopify::CustomerPrivacy.new(hook: hook, payload: { 'customer' => { 'id' => 123 } }, generation: generation) }

  around do |example|
    key = ActiveRecord::Encryption::Key.new(Digest::SHA256.digest('shopify-selection-privacy-test'))
    ActiveRecord::Encryption.with_encryption_context(key_provider: ActiveRecord::Encryption::KeyProvider.new([key])) { example.run }
  end

  before { allow(Shopify::ApiContext).to receive(:admin_client).with(hook: hook).and_return(client) }

  it 'locks the hook before the contact when remembering a selection' do
    allow(client).to receive(:query).and_return(response)
    expect(hook).to receive(:with_lock).ordered.and_call_original
    expect(contact).to receive(:with_lock).ordered.and_call_original
    lookup.perform
    expect(contact.reload.shopify_customer).to eq(selection)
  end

  it 'does not recreate a selection when customer redaction completes during the provider request' do
    allow(client).to receive(:query) do
      privacy.redact
      response
    end
    lookup.perform
    expect(contact.reload.shopify_customer).to be_nil
  end

  it 'clears a selection saved before customer redaction' do
    allow(client).to receive(:query).and_return(response)
    lookup.perform
    expect(contact.reload.shopify_customer).to eq(selection)
    privacy.redact
    expect(contact.reload.shopify_customer).to be_nil
  end

  it 'does not save a selection after the installation is disabled during the provider request' do
    allow(client).to receive(:query) do
      hook.update!(status: :disabled)
      response
    end
    lookup.perform
    expect(contact.reload.shopify_customer).to be_nil
  end

  it 'does not save an old request into a newer installation generation' do
    allow(client).to receive(:query) do
      hook.update!(settings: { installation_generation: SecureRandom.uuid })
      response
    end
    lookup.perform
    expect(contact.reload.shopify_customer).to be_nil
  end

  it 'preserves a newer selection when an older lookup invalidates its original selection' do
    contact.update!(shopify_customer: selection.merge('id' => 'gid://shopify/Customer/999'))
    allow(client).to receive(:query).and_return(response)
    allow(contact).to receive(:with_lock).and_wrap_original do |original, &block|
      Contact.find(contact.id).update!(shopify_customer: selection)
      original.call(&block)
    end
    Shopify::OrderLookup.new(hook: hook, contact: contact).perform
    expect(contact.reload.shopify_customer).to eq(selection)
  end

  it 'does not erase another customer selected after redaction enumerates contacts' do
    contact.update!(shopify_customer: selection)
    contacts = Contact.where(id: contact.id)
    allow(contacts).to receive(:find_each).and_yield(contact)
    allow(privacy).to receive(:linked_contacts).and_return(contacts)
    next_selection = selection.merge('id' => 'gid://shopify/Customer/124')
    allow(contact).to receive(:with_lock).and_wrap_original do |original, &block|
      Contact.find(contact.id).update!(shopify_customer: next_selection)
      original.call(&block)
    end
    privacy.redact
    expect(contact.reload.shopify_customer).to eq(next_selection)
  end
end

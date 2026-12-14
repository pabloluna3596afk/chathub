require 'rails_helper'

RSpec.describe Contact do
  let(:contact) { create(:contact, email: 'shopper@example.com', phone_number: '+593999999991', additional_attributes: { city: 'Quito' }) }
  let(:selection) { { 'id' => 'gid://shopify/Customer/123', 'shop' => 'store.myshopify.com', 'generation' => SecureRandom.uuid } }

  before { contact.update!(shopify_customer: selection) }

  it 'keeps the selection when unrelated contact data changes' do
    contact.update!(name: 'Updated name')

    expect(contact.reload.shopify_customer).to eq(selection)
  end

  it 'invalidates the selection when email changes and preserves other attributes' do
    contact.update!(email: 'another@example.com')

    expect(contact.reload.shopify_customer).to be_nil
    expect(contact.additional_attributes).to include('city' => 'Quito')
  end

  it 'invalidates the selection when the phone number changes' do
    contact.update!(phone_number: '+593999999992')

    expect(contact.reload.shopify_customer).to be_nil
  end
end

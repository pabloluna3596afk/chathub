require 'rails_helper'

RSpec.describe Shopify::ShopDomain do
  describe '.valid?' do
    it 'accepts valid Shopify domains' do
      expect(described_class.valid?('store.myshopify.com')).to be(true)
      expect(described_class.valid?('my-store.myshopify.io')).to be(true)
      expect(described_class.valid?('a.myshopify.com')).to be(true)
    end

    it 'rejects domains with a trailing hyphen in the shop label' do
      expect(described_class.valid?('bad-.myshopify.com')).to be(false)
    end
  end

  describe '.app_url' do
    %w[first-store.myshopify.com second-store.myshopify.com my-store.myshopify.io].each do |shop|
      it "returns to the app inside #{shop}" do
        expect(described_class.app_url(shop, 'client-123')).to eq("https://#{shop}/admin/apps/client-123")
      end
    end

    it 'encodes the client id as a single path segment' do
      expect(described_class.app_url('store.myshopify.com', 'client/id?key=value'))
        .to eq('https://store.myshopify.com/admin/apps/client%2Fid%3Fkey%3Dvalue')
    end

    it 'does not build a return address without a configured client id' do
      expect(described_class.app_url('store.myshopify.com', nil)).to be_nil
    end

    it 'does not build a return address for a domain outside Shopify' do
      expect(described_class.app_url('store.myshopify.com.example.com', 'client-123')).to be_nil
    end
  end
end

require 'rails_helper'

RSpec.describe PortalAnalyticsHelper do
  let(:portal) { build(:portal, custom_domain: 'docs.customer.test') }

  before do
    allow(helper.request).to receive(:host).and_return('docs.customer.test')
  end

  around do |example|
    with_modified_env FRONTEND_URL: 'https://app.example.test', HELPCENTER_URL: 'https://help.example.test' do
      example.run
    end
  end

  it 'allows scripts on the matching independent custom domain' do
    expect(helper.portal_custom_scripts_allowed?(portal)).to be(true)
  end

  it 'compares case-insensitive hosts without a final DNS dot' do
    allow(helper.request).to receive(:host).and_return('DOCS.CUSTOMER.TEST.')

    expect(helper.portal_custom_scripts_allowed?(portal)).to be(true)
  end

  it 'rejects missing custom domains' do
    portal.custom_domain = nil
    expect(helper.portal_custom_scripts_allowed?(portal)).to be(false)
  end

  it 'rejects a different portal host' do
    allow(helper.request).to receive(:host).and_return('other.customer.test')

    expect(helper.portal_custom_scripts_allowed?(portal)).to be(false)
  end

  it 'rejects installation hosts and their subdomains even when saved as custom domains' do
    %w[app.example.test help.example.test tenant.help.example.test].each do |host|
      portal.custom_domain = host
      allow(helper.request).to receive(:host).and_return(host)

      expect(helper.portal_custom_scripts_allowed?(portal)).to be(false)
    end
  end

  it 'rejects previews and embedded pages on custom domains' do
    expect(helper.portal_custom_scripts_allowed?(portal, preview: true)).to be(false)
    expect(helper.portal_custom_scripts_allowed?(portal, embedded: true)).to be(false)
  end

  it 'rejects invalid installation URL configuration' do
    ['https://invalid host', 'missing-host'].each do |url|
      with_modified_env HELPCENTER_URL: url do
        expect(helper.portal_custom_scripts_allowed?(portal)).to be(false)
      end
    end
  end

  it 'rejects missing installation URL configuration' do
    with_modified_env FRONTEND_URL: nil, HELPCENTER_URL: nil do
      expect(helper.portal_custom_scripts_allowed?(portal)).to be(false)
    end
  end
end

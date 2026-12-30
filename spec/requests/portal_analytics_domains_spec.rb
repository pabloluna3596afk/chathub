require 'rails_helper'

RSpec.describe 'Portal analytics domains', type: :request do
  let(:analytics) do
    { gtm_container_id: 'GTM-TEST123', ga4_measurement_id: 'G-TEST123', hotjar_site_id: '1234567',
      plausible_domain: 'analytics.example.org', amplitude_api_key: 'abcdef1234567890abcdef1234567890ab',
      clarity_project_id: 'test123abc', meta_pixel_id: '123456789' }
  end
  let!(:portals) do
    %w[first second].map do |name|
      create(:portal, custom_domain: "#{name}.example.org", config: { allowed_locales: %w[en], analytics: analytics })
    end
  end

  around do |example|
    with_modified_env FRONTEND_URL: 'https://app.example.test', HELPCENTER_URL: 'https://help.example.test' do
      example.run
    end
  end

  %w[classic documentation].each do |layout|
    context "with the #{layout} layout" do
      before { portals.each { |portal| portal.update!(config: portal.config.merge('layout' => layout)) } }

      it 'omits every analytics provider on both installation hosts for two accounts' do
        hosts = %w[app.example.test help.example.test]
        portals.each do |portal|
          hosts.each do |host|
            get "https://#{host}/hc/#{portal.slug}/en"

            expect(response).to have_http_status(:ok)
            expect(response.body).not_to include('googletagmanager.com', 'static.hotjar.com', 'plausible.io', 'cdn.amplitude.com',
                                                 'www.clarity.ms', 'connect.facebook.net', 'www.facebook.com/tr')
          end
          expect(portal.reload.config['analytics']).to eq(analytics.stringify_keys)
        end
      end

      it 'keeps every provider and noscript tracking on each portal custom domain' do
        portals.each do |portal|
          get "https://#{portal.custom_domain}/hc/#{portal.slug}/en"

          expect(response).to have_http_status(:ok)
          expect(response.body).to include('gtm.js', 'ns.html?id=GTM-TEST123', 'gtag/js?id=G-TEST123', 'static.hotjar.com',
                                           'plausible.io', 'cdn.amplitude.com', 'www.clarity.ms', 'connect.facebook.net', 'www.facebook.com/tr')
        end
      end

      it 'keeps article content safe and tracking absent on shared hosts, previews and embedded pages' do
        portals.each do |portal|
          author = create(:user, account: portal.account)
          article = create(:article, portal: portal, account: portal.account, author: author, status: :published,
                                     content: "<script src=\"https://untrusted.example/tracker.js\"></script>\n\n" \
                                              "[Gist](https://gist.github.com/example/abc123)\n\n" \
                                              '[Video](https://example.wistia.com/medias/abc123def4)')
          draft = create(:article, portal: portal, account: portal.account, author: author, status: :draft)
          token = draft.signed_id(purpose: :preview, expires_in: 1.hour)
          paths = ["/hc/#{portal.slug}/articles/#{article.slug}", "/hc/#{portal.slug}/en?show_plain_layout=true",
                   "/hc/#{portal.slug}/articles/#{draft.slug}?preview_token=#{token}"]
          paths.each do |path|
            get "https://help.example.test#{path}"

            expect(response).to have_http_status(:ok)
            page = Nokogiri::HTML5(response.body)
            expect(page.css('script[src*="untrusted.example"], script[src*="gist.github.com"], script[src*="wistia.com"]')).to be_empty
            expect(response.body).not_to include('googletagmanager.com', 'www.facebook.com/tr')
          end

          get "https://#{portal.custom_domain}#{paths.first}"
          expect(response).to have_http_status(:ok)
          expect(response.body).to include('https://gist.github.com/example/abc123.js', 'https://fast.wistia.com/player.js')

          paths.drop(1).each do |path|
            get "https://#{portal.custom_domain}#{path}"

            expect(response).to have_http_status(:ok)
            expect(response.body).not_to include('googletagmanager.com', 'www.facebook.com/tr')
          end
        end
      end
    end
  end

  it 'does not treat an installation host saved as a custom domain as an independent domain' do
    portal = portals.first
    portal.update!(custom_domain: 'help.example.test')

    get "https://help.example.test/hc/#{portal.slug}/en"

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include('googletagmanager.com', 'www.facebook.com/tr')
  end
end

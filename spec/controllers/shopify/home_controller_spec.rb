require 'rails_helper'

RSpec.describe Shopify::HomeController, type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:shop) { 'test-store.myshopify.com' }
  let(:hook) do
    create(:integrations_hook, :shopify, account: account, reference_id: shop,
                                         shopify_token_metadata: { shopify_user_id: '123', chathub_admin_user_id: admin.id })
  end
  let(:payload) do
    { dest: "https://#{shop}", iss: "https://#{shop}/admin", sub: '123', aud: 'local-client',
      exp: 1.minute.from_now.to_i, nbf: 1.minute.ago.to_i }
  end
  let(:token) { JWT.encode(payload, 'local-test-secret', 'HS256') }
  let(:headers) { { 'Authorization' => "Bearer #{token}" } }

  around do |example|
    with_modified_env('FRONTEND_URL' => nil) { example.run }
  end

  before do
    allow(ViteRuby.instance.manifest).to receive(:vite_client_src).and_return(nil)
    allow(ViteRuby.instance.manifest).to receive(:resolve_entries).and_return(scripts: [], imports: [], stylesheets: [])
    account.enable_features!('shopify_integration')
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('ENABLE_SHOPIFY_INTEGRATION', 'false').and_return(true)
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_ID', nil).and_return('local-client')
    allow(GlobalConfigService).to receive(:load).with('SHOPIFY_CLIENT_SECRET', nil).and_return('local-test-secret')
  end

  it 'loads App Bridge synchronously before the application entrypoint' do
    get '/shopify/home'

    document = Nokogiri::HTML(response.body)
    bridge = document.at_css('script[src="https://cdn.shopify.com/shopifycloud/app-bridge.js"]')
    expect(bridge).to be_present
    expect(bridge.attribute('defer')).to be_nil
    expect(bridge.attribute('async')).to be_nil
    expect(document.css('head script').first).to eq(bridge)
    expect(response.headers['Content-Security-Policy']).to include('https://admin.shopify.com')
    expect(response.headers['X-Frame-Options']).to be_nil
  end

  it 'offers one direct connection button without manual continuation or refresh' do
    get '/shopify/home'

    document = Nokogiri::HTML(response.body)
    expect(document.css('#connect-account').length).to eq(1)
    expect(document.at_css('#continue-link')).to be_nil
    expect(document.at_css('#refresh-status')).to be_nil
  end

  %w[home notices privacy help].each do |section|
    it "defers Polaris after synchronous App Bridge and includes CSS in the head for #{section}" do
      allow(ViteRuby.instance.manifest).to receive(:resolve_entries)
        .and_return(scripts: ['/vite-test/shopify.js'], imports: [], stylesheets: ['/vite-test/shopify.css'])

      get(section == 'home' ? '/shopify/home' : "/shopify/home/#{section}")

      document = Nokogiri::HTML(response.body)
      scripts = document.css('head script[src]')
      expect(scripts.map { |script| script['src'] }).to eq(
        ['https://cdn.shopify.com/shopifycloud/app-bridge.js', 'https://cdn.shopify.com/shopifycloud/polaris-2.js',
         '/vite-test/shopify.js']
      )
      expect(scripts.first.attribute('defer')).to be_nil
      expect(scripts.first.attribute('async')).to be_nil
      expect(scripts[1].attribute('defer')).to be_present
      expect(scripts[1].attribute('async')).to be_nil
      expect(document.at_css('head link[rel="stylesheet"]')['href']).to eq('/vite-test/shopify.css')
      expect(document.css('body link[rel="stylesheet"]')).to be_empty
    end

    it "renders an accessible loader before the hidden #{section} content" do
      get(section == 'home' ? '/shopify/home' : "/shopify/home/#{section}")

      document = Nokogiri::HTML(response.body)
      loader = document.at_css('#shopify-loading')
      expect(loader['role']).to eq('status')
      expect(loader['aria-live']).to eq('polite')
      expect(loader.attribute('hidden')).to be_nil
      expect(loader.text.strip).to eq('Loading…')
      expect(loader.next_element['id']).to eq('shopify-content')
    end

    it "keeps the #{section} components hidden and respects reduced motion while loading" do
      get(section == 'home' ? '/shopify/home' : "/shopify/home/#{section}")

      document = Nokogiri::HTML(response.body)
      content = document.at_css('#shopify-content')
      expect(content.attribute('hidden')).to be_present
      expect(content['aria-busy']).to eq('true')
      expect(content.at_css('s-page')).to be_present
      expect(content.at_css('s-app-nav')).to be_present
      expect(document.at_css('head style').text).to include(
        'prefers-reduced-motion: reduce', 'animation: none',
        '#shopify-content[hidden] { display: none !important; }',
        '#shopify-content :not(:defined) { visibility: hidden; }'
      )
    end

    it "groups the #{section} connection status with its actions at the top right without a connected banner" do
      get(section == 'home' ? '/shopify/home' : "/shopify/home/#{section}")

      document = Nokogiri::HTML(response.body)
      actions = document.at_css('s-page > s-stack[slot="supplemental-start"]')
      expect(actions['justifycontent']).to eq('end')
      expect(actions.css('#connection-badge, #open-chathub, #connect-account').length).to eq(3)
      expect(document.css('#connection-badge').length).to eq(1)
      expect(document.at_css('#connection-banner').attribute('hidden')).to be_present
      expect(document.at_css('#connection-status').text).to be_empty
    end
  end

  it 'provides the new connection copy before translated locales have been synced' do
    get '/shopify/home', params: { page: 'help', locale: 'es' }

    document = Nokogiri::HTML(response.body)
    copy = JSON.parse(document.at_css('#shopify-copy').text).fetch('home')
    expect(copy.fetch('preparing')).to be_present
    expect(copy).not_to have_key('popup_blocked')
    expect(copy.fetch('authorization_opened')).to include('Abriendo ChatHub')
    expect(document.at_css('s-page').text).to include('updates automatically')
  end

  it 'restricts framing to the current shop and Shopify Admin' do
    get '/shopify/home', params: { shop: shop }

    expect(response.headers['Content-Security-Policy']).to eq("frame-ancestors https://admin.shopify.com https://#{shop};")
  end

  it 'does not include an invalid shop in the framing policy' do
    get '/shopify/home', params: { shop: 'store.myshopify.com.evil.example' }

    expect(response.headers['Content-Security-Policy']).to eq('frame-ancestors https://admin.shopify.com;')
  end

  it 'keeps the embedded context across navigation and language changes without propagating tokens' do
    get '/shopify/home', params: { shop: shop, host: 'admin-context', embedded: '1', id_token: token }

    document = Nokogiri::HTML(response.body)
    links = document.css('s-app-nav s-link, s-link[lang]')
    expect(links.length).to eq(5)
    links.each do |link|
      query = URI.decode_www_form(URI.parse(link['href']).query).to_h
      expect(query).to include('shop' => shop, 'host' => 'admin-context', 'embedded' => '1')
      expect(query).not_to have_key('id_token')
    end
  end

  it 'gives App Bridge distinct paths for each sidebar section' do
    get '/shopify/home', params: { shop: shop, host: 'admin-context', embedded: '1', locale: 'en' }

    links = Nokogiri::HTML(response.body).css('s-app-nav s-link')
    expect(links.map { |link| URI.parse(link['href']).path }).to eq(
      ['/shopify/home', '/shopify/home/privacy', '/shopify/home/help']
    )
    expect(links.count { |link| link['rel'] == 'home' }).to eq(1)
  end

  %w[privacy help].each do |section|
    it "renders #{section} when Shopify navigates using only the sidebar path" do
      get "/shopify/home/#{section}", params: { locale: 'en', shop: shop }

      expect(response).to have_http_status(:ok)
      document = Nokogiri::HTML(response.body)
      copy = JSON.parse(document.at_css('#shopify-copy').text)
      expect(copy.fetch('page')).to eq(section)
      expect(document.at_css('s-page')['heading']).to eq(I18n.t("shopify.embedded.pages.#{section}", locale: :en))
      expect(response.headers['Content-Security-Policy']).to include("https://#{shop}")
    end
  end

  %w[en es].product(%w[home privacy help notices]).each do |locale, section|
    it "keeps notifications out of the #{section} page in #{locale} for this submission" do
      path = section == 'home' ? '/shopify/home' : "/shopify/home/#{section}"
      get path, params: { locale: locale }

      expect(response).to have_http_status(:ok)
      document = Nokogiri::HTML(response.body)
      copy = JSON.parse(document.at_css('#shopify-copy').text)
      expect(copy.fetch('notices_enabled')).to be(false)
      expect(copy.fetch('page')).to eq(section == 'notices' ? 'home' : section)
      document.css('script').remove
      expect(document.text).not_to match(/notifications|avisos|WhatsApp/i)
      expect(document.at_css('s-link[href*="/notices"]')).to be_nil
      expect(document.at_css('#notice-summary')).to be_nil
    end
  end

  it 'can restore the original notification UI through the release setting' do
    stub_const('Shopify::HomeHelper::NOTICES_ENABLED', true)
    get '/shopify/home/notices', params: { locale: 'en' }

    document = Nokogiri::HTML(response.body)
    expect(document.css('s-app-nav s-link').length).to eq(4)
    expect(document.at_css('#notices-section')).to be_present
  end

  it 'provides support by email before connecting a ChatHub account' do
    allow(GlobalConfigService).to receive(:load).with('MAILER_SUPPORT_EMAIL', nil).and_return('soporte@paluhub.com')
    get '/shopify/home', params: { page: 'help', locale: 'en' }

    support = Nokogiri::HTML(response.body).at_css('#support-chathub')
    expect(support['href']).to eq('mailto:soporte@paluhub.com')
    expect(support.attribute('disabled')).to be_nil
    expect(response.body).not_to include('Coming soon')
  end

  it 'does not advertise unavailable delivery notifications' do
    get '/shopify/home', params: { page: 'notices', locale: 'en' }

    expect(response.body).not_to include('Order delivered', 'Coming soon')
  end

  describe 'Shopify-initiated account linking' do
    let(:credentials) do
      { access_token: 'exchanged-access', refresh_token: 'exchanged-refresh', expires_in: 86_400,
        refresh_token_expires_in: 2_592_000, scope: Shopify::IntegrationHelper::REQUIRED_SCOPES.join(',') }
    end

    around do |example|
      previous = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      with_modified_env('ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY' => 'shopify-test-primary',
                        'ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY' => 'shopify-test-deterministic',
                        'ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT' => 'shopify-test-salt') do
        key = ActiveRecord::Encryption::Key.new(Digest::SHA256.digest('shopify-test-primary'))
        provider = ActiveRecord::Encryption::KeyProvider.new([key])
        ActiveRecord::Encryption.with_encryption_context(key_provider: provider) { example.run }
      end
    ensure
      ActionController::Base.allow_forgery_protection = previous
    end

    before do
      stub_request(:post, "https://#{shop}/admin/oauth/access_token")
        .with(body: hash_including('subject_token' => token,
                                   'subject_token_type' => 'urn:ietf:params:oauth:token-type:id_token',
                                   'requested_token_type' => 'urn:shopify:params:oauth:token-type:offline-access-token', 'expiring' => '1'))
        .to_return(status: 200, body: credentials.to_json, headers: { 'Content-Type' => 'application/json' })
    end

    it 'exchanges a signed token and returns an authorization URL without connecting an account' do
      post '/shopify/home/link', headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      link = URI.parse(response.parsed_body.fetch('link_url'))
      expect(link.to_s).to start_with('http://www.example.com/app#shopify_link=')
      nonce = URI.decode_www_form(link.fragment).to_h.fetch('shopify_link')
      intent = ShopifyInstallationIntent.lookup!(nonce)
      expect(intent.credentials.fetch('shopify_user_id')).to eq('123')
      expect(account.hooks.where(app_id: 'shopify')).to be_empty
    end

    it '[fila 13 / R10] hands Shopify\'s language to the sign-in screen, but only one ChatHub has' do
      { 'es' => 'es', 'pt-BR' => 'pt_BR', 'pt-PT' => 'pt', 'EN' => 'en' }.each do |sent, kept|
        post '/shopify/home/link', params: { locale: sent }, headers: headers, as: :json
        fragment = URI.decode_www_form(URI.parse(response.parsed_body.fetch('link_url')).fragment).to_h
        expect(fragment.fetch('shopify_locale')).to eq(kept), "#{sent} should become #{kept}"
      end
    end

    it '[R10] leaves the language out when it is unknown or not a plain language code' do
      ['xx', '<script>', 'es;rm', ''].each do |sent|
        post '/shopify/home/link', params: { locale: sent }, headers: headers, as: :json
        fragment = URI.decode_www_form(URI.parse(response.parsed_body.fetch('link_url')).fragment).to_h
        expect(fragment).not_to have_key('shopify_locale')
        expect(fragment).to have_key('shopify_link')
      end
    end

    it 'requires login, confirms an account once and refreshes the embedded status' do
      post '/shopify/home/link', headers: headers, as: :json
      nonce = URI.decode_www_form(URI.parse(response.parsed_body.fetch('link_url')).fragment).to_h.fetch('shopify_link')
      path = "/api/v1/accounts/#{account.id}/integrations/shopify"
      post "#{path}/link_preview", params: { nonce: nonce }, as: :json
      expect(response).to have_http_status(:unauthorized)

      auth = admin.create_new_auth_token
      get "#{path}/link_session", headers: auth, as: :json
      csrf_token = response.parsed_body.fetch('csrf_token')
      post "#{path}/link", params: { nonce: nonce }, headers: auth, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      auth['X-CSRF-Token'] = csrf_token
      post "#{path}/link_preview", params: { nonce: nonce }, headers: auth, as: :json
      expect(response.parsed_body.fetch('account')).to eq('id' => account.id, 'name' => account.name)
      post "#{path}/link", params: { nonce: nonce }, headers: auth, as: :json
      expect(response).to have_http_status(:ok)
      linked_hook = account.hooks.find_by!(app_id: 'shopify')
      expect(linked_hook).to have_attributes(access_token: 'exchanged-access',
                                             shopify_token_metadata: include('shopify_user_id' => '123', 'chathub_admin_user_id' => admin.id))

      get '/shopify/home/status', headers: headers
      expect(response.parsed_body).to include('authorized' => true, 'account' => { 'id' => account.id, 'name' => account.name })
      post "#{path}/link", params: { nonce: nonce }, headers: auth, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'connects this store when the account only has a store that was disconnected before' do
      old_hook = create(:integrations_hook, :shopify, account: account, reference_id: 'old-store.myshopify.com', status: :disabled)

      link_store

      expect(response).to have_http_status(:ok)
      expect(old_hook.reload).to have_attributes(reference_id: shop, status: 'enabled', access_token: 'exchanged-access')
      get '/shopify/home/status', headers: headers
      expect(response.parsed_body).to include('authorized' => true)
    end

    it 'names the active store and only replaces it after an explicit confirmation' do
      old_hook = create(:integrations_hook, :shopify, account: account, reference_id: 'old-store.myshopify.com')

      nonce, auth = link_store
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to include('code' => 'replace_required')
      expect(old_hook.reload.reference_id).to eq('old-store.myshopify.com')

      path = "/api/v1/accounts/#{account.id}/integrations/shopify"
      post "#{path}/link_preview", params: { nonce: nonce }, headers: auth, as: :json
      expect(response.parsed_body).to include('replaces' => 'old-store.myshopify.com')
      post "#{path}/link", params: { nonce: nonce, replace: true }, headers: auth, as: :json
      expect(response).to have_http_status(:ok)
      expect(old_hook.reload).to have_attributes(reference_id: shop, status: 'enabled')
    end

    def link_store
      post '/shopify/home/link', headers: headers, as: :json
      nonce = URI.decode_www_form(URI.parse(response.parsed_body.fetch('link_url')).fragment).to_h.fetch('shopify_link')
      path = "/api/v1/accounts/#{account.id}/integrations/shopify"
      auth = admin.create_new_auth_token
      get "#{path}/link_session", headers: auth, as: :json
      auth['X-CSRF-Token'] = response.parsed_body.fetch('csrf_token')
      post "#{path}/link", params: { nonce: nonce }, headers: auth, as: :json
      [nonce, auth]
    end

    it 'does not create an intent when Shopify rejects the token exchange' do
      stub_request(:post, "https://#{shop}/admin/oauth/access_token")
        .to_return(status: 400, body: { error: 'invalid_grant' }.to_json, headers: { 'Content-Type' => 'application/json' })
      expect { post '/shopify/home/link', headers: headers, as: :json }.not_to change(ShopifyInstallationIntent, :count)
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  %w[home notices privacy help].each do |page|
    it "renders the #{page} shell without disclosing account data" do
      hook
      get '/shopify/home', params: { page: page, locale: 'es' }

      expect(response).to have_http_status(:ok), response.body
      expect(response.body).to include('s-app-nav', 'polaris-2.js', 'lang="es"')
      expect(response.body).not_to include(account.name, 'local-test-secret')
      expect(response.headers['Cache-Control']).to include('no-store')
    end
  end

  it 'returns the linked account for the verified Shopify administrator' do
    hook
    get '/shopify/home/status', headers: headers

    expect(response.parsed_body).to include('authorized' => true, 'account' => { 'id' => account.id, 'name' => account.name })
    expect(response.body).not_to include(hook.access_token)
  end

  it 'does not expose account details to a different Shopify user' do
    hook
    payload[:sub] = 'another-user'
    get '/shopify/home/status', headers: headers

    expect(response.parsed_body).to eq('shop' => shop, 'connected' => true, 'authorized' => false)
  end

  it 'rejects an expired signed session' do
    payload[:exp] = 1.minute.ago.to_i
    get '/shopify/home/status', headers: headers

    expect(response).to have_http_status(:unauthorized)
  end

  it 'rejects a session for another application' do
    payload[:aud] = 'another-client'
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: headers, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'requires a token for every private endpoint' do
    get '/shopify/home/status'
    expect(response).to have_http_status(:unauthorized)
    post '/shopify/home/link', as: :json
    expect(response).to have_http_status(:unauthorized)
    delete '/shopify/home/disconnect', params: { confirmed: true }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'requires explicit boolean confirmation before disconnecting' do
    hook
    delete '/shopify/home/disconnect', params: { confirmed: 'true' }, headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(hook.reload).to be_enabled
  end

  it 'disconnects through the existing service and preserves another store' do
    hook
    other = create(:integrations_hook, :shopify, reference_id: 'other-store.myshopify.com')
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: headers, as: :json

    expect(response).to have_http_status(:no_content)
    expect(hook.reload).to be_disabled
    expect(hook.access_token).to be_nil
    expect(other.reload).to be_enabled
    get '/shopify/embedded_notices', headers: headers
    expect(response).to have_http_status(:unauthorized)
  end

  it 'prevents a different Shopify user from disconnecting the store' do
    hook
    payload[:sub] = 'another-user'
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: headers, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(hook.reload).to be_enabled
  end

  it 'rejects revoked ChatHub administration permissions' do
    hook
    account.account_users.find_by!(user: admin).update!(role: :agent)
    delete '/shopify/home/disconnect', params: { confirmed: true }, headers: headers, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(hook.reload).to be_enabled
  end
end

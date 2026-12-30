require 'rails_helper'

RSpec.describe 'Portal availability request contract', type: :request do
  around do |example|
    with_modified_env FRONTEND_URL: 'http://app.example.test', HELPCENTER_URL: 'http://help.example.test' do
      example.run
    end
  end

  companies = %w[Alameda Boreal]
  protection_states = [false, true]
  %w[classic documentation].each do |layout|
    protection_states.each do |protected|
      it "withdraws and restores both companies' #{layout} portals with password protection #{protected}" do
        companies.each_with_index do |name, index|
          account = create(:account, name: name)
          administrator = create(:user, account: account, role: :administrator)
          portal = create(:portal, account: account, name: name, custom_domain: "empresa#{index}.example.org",
                                   config: { allowed_locales: ['en'], default_locale: 'en', layout: layout })
          portal.update!(config: portal.config.merge('visibility' => 'private_with_password'), password: 'local-portal-password') if protected
          create(:article, account: account, portal: portal, author: administrator, title: "Article #{name}")
          url = "/api/v1/accounts/#{account.id}/portals/#{portal.slug}"
          headers = administrator.create_new_auth_token

          get "http://#{portal.custom_domain}/"
          expect(response).to have_http_status(protected ? :redirect : :ok)

          put url, params: { portal: { archived: true } }, headers: headers, as: :json
          expect(response).to have_http_status(:ok)

          ["http://help.example.test/hc/#{portal.slug}/en", "http://#{portal.custom_domain}/hc/#{portal.slug}/en",
           "http://#{portal.custom_domain}/"].each do |path|
            get path

            expect(response).to have_http_status(:not_found)
          end
          expect(response.body).to be_empty
          expect(response.headers['Cache-Control']).to eq('no-store')

          put url, params: { portal: { archived: false } }, headers: headers, as: :json
          expect(response).to have_http_status(:ok)
          get "http://#{portal.custom_domain}/"
          expect(response).to have_http_status(protected ? :redirect : :ok)
        end
      end
    end
  end
end

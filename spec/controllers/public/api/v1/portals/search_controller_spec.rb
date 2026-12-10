require 'rails_helper'

RSpec.describe 'Public Help Center search', type: :request do
  let(:account) { create(:account) }
  let(:author) { create(:user, account: account) }
  let(:portal) do
    create(:portal, account: account, custom_domain: 'www.example.com',
                    config: { allowed_locales: %w[en es], default_locale: 'en', layout: layout })
  end

  result_labels = {
    1 => 'Se encontró 1 resultado',
    2 => 'Se encontraron 2 resultados',
    5 => 'Se encontraron 5 resultados',
    21 => 'Se encontraron 21 resultados'
  }.freeze

  %w[classic documentation].each do |portal_layout|
    context "with the #{portal_layout} layout" do
      let(:layout) { portal_layout }

      it 'keeps search result pages out of search engines without a canonical link' do
        create(:article, account: account, portal: portal, author: author, locale: 'es', title: 'matchingcase')

        get "/hc/#{portal.slug}/es/search", params: { query: 'matchingcase', page: 1 }

        expect(response).to have_http_status(:success)
        expect(response.headers['X-Robots-Tag']).to eq('noindex')
        expect(Nokogiri::HTML5(response.body).css('head link[rel="canonical"]')).to be_empty
      end

      result_labels.each do |count, expected|
        it "renders the Spanish count for #{count} matching articles" do
          create_list(:article, count, account: account, portal: portal, author: author, locale: 'es',
                                       title: 'matchingcase', content: 'Search count regression')

          get "/hc/#{portal.slug}/es/search", params: { query: 'matchingcase' }

          expect(response).to have_http_status(:success)
          expect(response.body).to include(expected)
        end
      end

      it 'shows the empty result message for a nonmatching query' do
        create(:article, account: account, portal: portal, author: author, locale: 'es', title: 'matchingcase')

        get "/hc/#{portal.slug}/es/search", params: { query: 'missingcase' }

        expect(response).to have_http_status(:success)
        expect(Nokogiri::HTML5(response.body).text).to include("No se han encontrado resultados para 'missingcase'")
        expect(response.body).not_to include('Se encontró', 'Se encontraron')
      end
    end
  end
end

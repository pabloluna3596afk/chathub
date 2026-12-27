require 'rails_helper'

RSpec.describe 'Help center article translation isolation', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:portal) { create(:portal, account: account, custom_domain: 'www.example.com') }
  let(:article) { create(:article, portal: portal, author: admin) }
  let(:private_portal) do
    create(:portal, config: { visibility: 'private_with_password' }, password: 'private-portal-password')
  end
  let!(:private_article) do
    create(:article, portal: private_portal, title: 'Private translation', content: 'Confidential portal content')
  end

  it 'rejects a foreign translation root before creating an article' do
    expect do
      post "/api/v1/accounts/#{account.id}/portals/#{portal.slug}/articles",
           params: { article: { title: 'Public guide', content: 'Public content', author_id: admin.id,
                                associated_article_id: private_article.id } },
           headers: admin.create_new_auth_token
    end.not_to(change { portal.articles.count })

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['attributes']).to include('associated_article_id')
  end

  it 'rejects moving a private article into a public translation family' do
    private_admin = create(:user, account: private_portal.account, role: :administrator)

    put "/api/v1/accounts/#{private_portal.account_id}/portals/#{private_portal.slug}/articles/#{private_article.id}",
        params: { article: { associated_article_id: article.id } },
        headers: private_admin.create_new_auth_token

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['attributes']).to include('associated_article_id')
    expect(private_article.reload.associated_article_id).to be_nil
  end

  it 'rejects a translation root from another portal in the same account' do
    other_portal = create(:portal, account: account)
    other_article = create(:article, portal: other_portal, author: admin)

    put "/api/v1/accounts/#{account.id}/portals/#{portal.slug}/articles/#{article.id}",
        params: { article: { associated_article_id: other_article.id } },
        headers: admin.create_new_auth_token

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['attributes']).to include('associated_article_id')
    expect(article.reload.associated_article_id).to be_nil
  end

  it 'does not serialize an existing foreign translation on public article routes' do
    private_article.update_column(:associated_article_id, article.id) # rubocop:disable Rails/SkipsModelValidations

    ["/hc/#{portal.slug}/en/articles.json", "/hc/#{portal.slug}/articles/#{article.slug}.json"].each do |path|
      get path

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include(private_article.title, private_article.content)
    end
  end
end

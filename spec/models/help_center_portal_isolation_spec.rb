require 'rails_helper'

RSpec.describe Article, 'portal isolation' do
  let(:account) { create(:account) }
  let(:portal) { create(:portal, account: account) }
  let(:other_portal) { create(:portal, account: account) }
  let(:category) { create(:category, portal: portal, locale: 'en') }
  let(:other_category) { create(:category, portal: other_portal, locale: 'en') }
  let(:author) { create(:user, account: account) }

  it 'allows an article category from its own portal' do
    expect(build(:article, portal: portal, category: category, author: author)).to be_valid
  end

  it 'rejects an article category from another portal in the same account' do
    article = build(:article, portal: portal, category: other_category)

    expect(article).not_to be_valid
    expect(article.errors[:category_id]).to include('is invalid')
  end

  it 'rejects an article category from another account' do
    article = build(:article, portal: portal, category: create(:category))

    expect(article).not_to be_valid
    expect(article.errors[:category_id]).to include('is invalid')
  end

  it 'rejects a missing article category' do
    article = build(:article, portal: portal, category_id: Category.maximum(:id).to_i + 1)

    expect(article).not_to be_valid
    expect(article.errors[:category_id]).to include('is invalid')
  end

  it 'allows clearing an article category' do
    article = create(:article, portal: portal, category: category)

    expect(article.update(category_id: nil)).to be true
  end

  it 'keeps legacy articles editable without exposing them through a foreign category' do
    article = create(:article, portal: portal, category: category, status: :published)
    article.update_column(:category_id, other_category.id) # rubocop:disable Rails/SkipsModelValidations

    expect(article.reload.update(title: 'Updated guide')).to be true
    expect(other_category.published_articles).not_to include(article)
    expect(category.published_articles).not_to include(article)
  end

  it 'allows parent and translation categories from the same portal' do
    child = build(:category, portal: portal, slug: 'child', parent_category: category, root_category: category)

    expect(child).to be_valid
  end

  it 'rejects parent and translation categories from a different portal' do
    child = build(:category, portal: portal, parent_category: other_category, root_category: other_category)

    expect(child).not_to be_valid
    expect(child.errors[:parent_category_id]).to include('is invalid')
    expect(child.errors[:associated_category_id]).to include('is invalid')
  end

  it 'rejects parent and translation categories that do not exist' do
    missing_id = Category.maximum(:id).to_i + 1
    child = build(:category, portal: portal, parent_category_id: missing_id, associated_category_id: missing_id)

    expect(child).not_to be_valid
    expect(child.errors[:parent_category_id]).to include('is invalid')
    expect(child.errors[:associated_category_id]).to include('is invalid')
  end

  it 'keeps categories editable after their parent and translation root are deleted' do
    child = create(:category, portal: portal, slug: 'child', parent_category: category, root_category: category)
    category.delete

    expect(child.reload.update(name: 'Updated category')).to be true
  end

  it 'only exposes published articles of the category portal' do
    published = create(:article, portal: portal, category: category, status: :published)
    create(:article, portal: portal, category: category, status: :draft)
    foreign = create(:article, portal: other_portal, category: other_category, status: :published)
    foreign.update_column(:category_id, category.id) # rubocop:disable Rails/SkipsModelValidations

    expect(category.published_articles).to contain_exactly(published)
  end

  it 'resolves article translation links within the portal' do
    article = create(:article, portal: portal, category: category)
    foreign = create(:article, portal: other_portal, category: other_category)

    expect { article.associate_root_article(foreign.id) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(article.reload.associated_article_id).to be_nil
  end
end

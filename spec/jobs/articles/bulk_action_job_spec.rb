require 'rails_helper'

RSpec.describe Articles::BulkActionJob, type: :job do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:portal) { create(:portal, account: account) }
  let!(:empty_article) { create(:article, portal: portal, account: account, author: user, content: nil, status: :draft) }
  let!(:article) { create(:article, portal: portal, account: account, author: user, status: :draft) }
  let!(:other_article) { create(:article, portal: portal, account: account, author: user, status: :draft) }

  it 'applies the action to the given articles and then tells the agent who started it' do
    expect { described_class.perform_now(portal, user, [article.id], 'update_status', 'archived') }
      .to have_enqueued_job(ActionCableBroadcastJob)
      .with([user.pubsub_token], 'article.bulk_action_completed',
            { account_id: account.id, portal_id: portal.id, status: 'completed', processed_count: 1, skipped_count: 0 })

    expect(article.reload).to be_archived
    expect(other_article.reload).to be_draft
  end

  it 'keeps going past an article that cannot be published' do
    described_class.perform_now(portal, user, [empty_article.id, article.id], 'update_status', 'published')

    expect(empty_article.reload).to be_draft
    expect(article.reload).to be_published
    expect(article.versions.first.user).to eq(user)
    expect(ActionCableBroadcastJob).to have_been_enqueued.with(
      [user.pubsub_token], 'article.bulk_action_completed',
      { account_id: account.id, portal_id: portal.id, status: 'completed', processed_count: 1, skipped_count: 1 }
    )
  end

  it 'reports an interrupted action without exposing internal error details' do
    allow(Articles::BulkActionService).to receive(:new).and_raise(StandardError, 'internal details')

    expect { described_class.perform_now(portal, user, [article.id], 'delete', nil) }.to raise_error(StandardError, 'internal details')

    expect(ActionCableBroadcastJob).to have_been_enqueued.with(
      [user.pubsub_token], 'article.bulk_action_completed', { account_id: account.id, portal_id: portal.id, status: 'failed' }
    )
  end
end

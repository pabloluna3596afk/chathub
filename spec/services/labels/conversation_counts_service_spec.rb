require 'rails_helper'

RSpec.describe Labels::ConversationCountsService do
  subject(:counts) { described_class.new(account: account, user: user).perform }

  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:other_inbox) { create(:inbox, account: account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:user) { admin }
  let!(:billing) { create(:label, account: account, title: 'billing') }
  let!(:urgent) { create(:label, account: account, title: 'urgent') }
  let!(:unused) { create(:label, account: account, title: 'unused') }

  before do
    create(:inbox_member, user: agent, inbox: inbox)
    create(:conversation, account: account, inbox: inbox, label_list: %w[billing urgent])
    create(:conversation, account: account, inbox: inbox, status: :resolved, label_list: %w[billing])
    create(:conversation, account: account, inbox: other_inbox, label_list: %w[billing])
  end

  it 'counts every status and leaves out the labels nobody uses' do
    expect(counts).to eq(billing.id => 3, urgent.id => 1)
    expect(counts).not_to have_key(unused.id)
  end

  it 'holds the same conversations the label list opens' do
    Current.account = account
    listed = ConversationFinder.new(admin, { status: 'all', assignee_type: 'all', labels: ['billing'] }).perform

    expect(counts[billing.id]).to eq(listed[:count][:all_count])
  end

  it 'ignores other accounts with the same label' do
    other_account = create(:account)
    other_label = create(:label, account: other_account, title: 'billing')
    create(:conversation, account: other_account, label_list: %w[billing])

    expect(counts[billing.id]).to eq(3)
    expect(counts).not_to have_key(other_label.id)
  end

  it 'ignores the contacts that carry the label' do
    create(:contact, account: account, label_list: %w[unused])

    expect(counts).not_to have_key(unused.id)
  end

  context 'when the user is an agent' do
    let(:user) { agent }

    it 'counts only the conversations of their inboxes' do
      expect(counts).to eq(billing.id => 2, urgent.id => 1)
    end
  end

  it 'reads the conversations once, whatever the number of labels' do
    create_list(:label, 5, account: account)
    user
    queries = []
    subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
      queries << payload[:sql] if payload[:sql].include?('taggings')
    end
    counts
    expect(queries.size).to eq(1)
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end
end

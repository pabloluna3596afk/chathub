require 'rails_helper'

RSpec.describe DataExports::Conversations::Selection do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }

  it 'selects the account’s rows in bounded keyset batches without including another account' do
    own = create_list(:conversation, 5, account: account, inbox: inbox)
    create(:conversation)
    selection = described_class.new(account: account, user: admin, filters: {})
    batches = []
    selection.each_id_batch(size: 2) { |ids| batches << ids }
    expect(batches.map(&:size)).to eq([2, 2, 1])
    expect(batches.flatten).to eq(own.map(&:id).sort.reverse)
  end

  it 'honors inbox permissions for an agent even without explicit inbox filters' do
    agent = create(:user, account: account, role: :agent)
    create(:inbox_member, inbox: inbox, user: agent)
    visible = create(:conversation, account: account, inbox: inbox)
    create(:conversation, account: account)
    selection = described_class.new(account: account, user: agent, filters: {})
    expect(selection.scope).to contain_exactly(visible)
  end

  it 'uses the displayed Captain status and the fork’s unassigned queue semantics' do
    assistant = create(:captain_assistant, account: account)
    ai = create(:conversation, account: account, inbox: inbox, status: :pending, ai_assignee: assistant)
    bot = create(:conversation, account: account, inbox: inbox, status: :pending)
    ordinary = create(:conversation, account: account, inbox: inbox, status: :open)
    expect(ai.reload).to be_pending
    open_rows = described_class.new(account: account, user: admin, filters: { 'statuses' => ['open'] }).scope
    pending_rows = described_class.new(account: account, user: admin, filters: { 'statuses' => ['pending'] }).scope
    unassigned = described_class.new(account: account, user: admin, filters: { 'assignee_ids' => [nil] }).scope
    expect(open_rows).to contain_exactly(ai, ordinary)
    expect(pending_rows).to contain_exactly(bot)
    expect(unassigned).to contain_exactly(bot, ordinary)
  end

  it 'applies inclusive start and exclusive end date boundaries' do
    start = Time.utc(2026, 1, 1)
    selected = create(:conversation, account: account, inbox: inbox, created_at: start)
    create(:conversation, account: account, inbox: inbox, created_at: start - 1.second)
    create(:conversation, account: account, inbox: inbox, created_at: start + 1.day)
    filters = { 'created_at' => { 'gte' => start.iso8601, 'lt' => (start + 1.day).iso8601 } }
    expect(described_class.new(account: account, user: admin, filters: filters).scope).to contain_exactly(selected)
  end

  it 'treats legacy labels outside the account’s allowlist as having no exported labels' do
    label = create(:label, account: account, title: 'vip')
    labeled = create(:conversation, account: account, inbox: inbox)
    labeled.add_labels('vip')
    unlabeled = create(:conversation, account: account, inbox: inbox)
    unlabeled.add_labels('unapproved-imported-tag')
    selection = described_class.new(account: account, user: admin, filters: { 'label_ids' => [label.id] })
    expect(selection.scope).to contain_exactly(labeled)
    expect(described_class.new(account: account, user: admin, filters: { 'label_ids' => [nil] }).scope).to contain_exactly(unlabeled)
  end

  it 'reuses advanced filter visibility and restores Current.account after a list query' do
    open_row = create(:conversation, account: account, inbox: inbox, status: :open)
    closed = create(:conversation, account: account, inbox: inbox, status: :resolved)
    payload = [{ attribute_key: 'status', filter_operator: 'equal_to', values: ['resolved'], query_operator: nil }]
    expect(described_class.new(account: account, user: admin, filters: {}, payload: payload).scope).to contain_exactly(closed)
    previous = create(:account)
    Current.account = previous
    selection = described_class.new(account: account, user: admin, filters: {}, list_filters: { 'status' => 'open' })
    expect(selection.scope).to contain_exactly(open_row)
    expect(Current.account).to eq(previous)
  ensure
    Current.reset
  end
end

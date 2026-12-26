require 'rails_helper'

RSpec.describe Labels::ConversationCountsService do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let!(:label) { create(:label, account: account, title: 'billing') }

  def counts_with(*permissions)
    role = create(:custom_role, account: account, permissions: permissions)
    account.account_users.find_by(user: agent).update!(role: :agent, custom_role: role)
    described_class.new(account: account, user: agent).perform
  end

  before do
    create(:inbox_member, user: agent, inbox: inbox)
    create(:conversation, account: account, inbox: inbox, assignee: agent, label_list: %w[billing])
    create(:conversation, account: account, inbox: inbox, assignee: nil, label_list: %w[billing])
    create(:conversation, account: account, inbox: inbox, assignee: create(:user, account: account), label_list: %w[billing])
    create(:conversation, account: account, inbox: create(:inbox, account: account), label_list: %w[billing])
  end

  it 'counts what each custom role can see' do
    expect(counts_with('conversation_manage')).to eq(label.id => 3)
    expect(counts_with('conversation_unassigned_manage')).to eq(label.id => 2)
    expect(counts_with('conversation_participating_manage')).to eq(label.id => 1)
  end

  it 'is empty for a role without conversations' do
    expect(counts_with('contact_manage')).to eq({})
  end
end

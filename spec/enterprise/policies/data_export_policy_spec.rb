require 'rails_helper'

RSpec.describe DataExportPolicy, type: :policy do
  let(:account) { create(:account) }
  let(:requester) { create(:user, account: account, role: :agent) }
  let(:membership) { requester.account_users.find_by!(account: account) }
  let(:user_context) { { user: requester, account: account, account_user: membership } }
  let(:custom_role) { create(:custom_role, account: account, permissions: ['contact_manage']) }
  let(:policy) { described_class.new(user_context, DataExport) }

  before do
    account.enable_features!('customer_data_export')
    membership.update!(custom_role: custom_role)
  end

  it 'preserves distinct contact and conversation export grants' do
    expect(policy.create?).to be(true)
    expect(policy.conversations?).to be(false)

    custom_role.update!(permissions: ['conversation_manage'])
    membership.reload
    expect(policy.create?).to be(false)
    expect(policy.conversations?).to be(true)
  end

  it 'does not grant exports for report or participation permissions' do
    custom_role.update!(permissions: %w[report_manage conversation_participating_manage])
    membership.reload
    expect(policy.index?).to be(false)
  end
end

require 'rails_helper'

RSpec.describe DataExportPolicy, type: :policy do
  let(:account) { create(:account) }
  let(:requester) { create(:user, account: account, role: :administrator) }
  let(:membership) { requester.account_users.find_by!(account: account) }
  let(:user_context) { { user: requester, account: account, account_user: membership } }
  let(:export) { DataExport.new(account: account, initiated_by: requester, data_type: 'contacts') }
  let(:policy) { described_class.new(user_context, export) }

  before { account.enable_features!('customer_data_export') }

  it 'uses the personal data entitlement independently of aggregate report permissions' do
    account.disable_features!('report_export', 'reports')
    expect(policy.show?).to be(true)
    expect(policy.conversations?).to be(true)

    account.disable_features!('customer_data_export')
    account.enable_features!('report_export', 'reports')
    expect(policy.show?).to be(false)
    expect(policy.conversations?).to be(false)
  end

  it 'denies a different requester even when both are administrators' do
    export.initiated_by = create(:user, account: account, role: :administrator)
    expect(policy.show?).to be(false)
  end

  it 'denies another account and a missing or unrelated membership' do
    export.account = create(:account)
    expect(policy.show?).to be(false)
    expect(described_class.new(user_context.merge(account_user: nil), DataExport).index?).to be(false)

    other = create(:user, account: account, role: :administrator)
    unrelated = other.account_users.find_by!(account: account)
    expect(described_class.new(user_context.merge(account_user: unrelated), DataExport).index?).to be(false)
  end

  it 'revokes downloads and retries when the administrator becomes an agent' do
    expect(policy.download?).to be(true)
    membership.update!(role: :agent)
    expect(policy.download?).to be(false)
    expect(policy.retry?).to be(false)
  end

  it 'scopes history to the current requester and account' do
    own = DataExport.create!(account: account, initiated_by: requester, name: 'Own', export_options: { column_names: ['name'] })
    other = create(:user, account: account, role: :administrator)
    DataExport.create!(account: account, initiated_by: other, name: 'Other', export_options: { column_names: ['name'] })
    expect(described_class::Scope.new(user_context, DataExport).resolve).to contain_exactly(own)
  end

  it 'revokes an existing export containing owners when that feature is disabled' do
    account.update!(plan: Plan.create!(name: 'Negocio', slug: 'negocio', feature_keys: %w[contact_owner customer_data_export]))
    account.enable_features!('contact_owner', 'customer_data_export')
    export.export_options = { column_names: %w[name assigned_agent] }
    expect(policy.download?).to be(true)
    account.update!(settings: { contact_owner_enabled: false })
    expect(policy.download?).to be(false)
  end
end

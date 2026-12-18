require 'rails_helper'

RSpec.describe DataExports::Admission do
  let(:account) { create(:account) }
  let(:requester) { create(:user, account: account, role: :administrator) }
  let(:admission) { described_class.new(account) }
  let(:options) { { column_names: ['name'] } }

  before { account.enable_features!('customer_data_export') }

  it 'shares two slots between contacts and conversations and retries a stalled entry in place' do
    first = admission.create!(requester: requester, type: 'contacts', options: options)
    admission.create!(requester: requester, type: 'conversations', options: { columns: ['conversation_display_id'] })
    expect { admission.create!(requester: requester, type: 'contacts', options: options) }.to raise_error(described_class::CapacityExceeded)
    expect { admission.retry!(first) }.to raise_error(described_class::RetryUnavailable)

    old_run = first.active_run_id
    travel 16.minutes do
      replacement = admission.retry!(first)
      expect(replacement.id).to eq(first.id)
      expect(replacement.active_run_id).not_to eq(old_run)
    end
    expect(admission.capacity).to eq(limit: 2, in_use: 2)
  end

  it 'requires a free slot to retry a failed export and releases a completed slot' do
    failed = admission.create!(requester: requester, type: 'contacts', options: options)
    failed.update!(status: :failed)
    active = admission.create!(requester: requester, type: 'contacts', options: options)
    admission.create!(requester: requester, type: 'contacts', options: options)
    expect { admission.retry!(failed) }.to raise_error(described_class::CapacityExceeded)
    active.update!(status: :completed)
    expect(admission.retry!(failed)).to be_pending
  end

  it 'rejects another account and revoked requester access on retry' do
    failed = admission.create!(requester: requester, type: 'contacts', options: options)
    failed.update!(status: :failed)
    expect { described_class.new(create(:account)).retry!(failed) }.to raise_error(ActiveRecord::RecordNotFound)

    requester.account_users.find_by!(account: account).update!(role: :agent)
    expect { admission.retry!(failed) }.to raise_error(Pundit::NotAuthorizedError)
    expect(failed.reload).to be_failed
  end

  it 'supersedes only a stalled active run when rerunning with changed options' do
    previous = admission.create!(requester: requester, type: 'contacts', options: options)
    expect do
      admission.create!(requester: requester, type: 'contacts', options: options, replacing: previous)
    end.to raise_error(DataExports::InvalidOptions)
    travel 16.minutes do
      replacement = admission.create!(requester: requester, type: 'contacts', options: options, replacing: previous)
      expect(replacement.id).not_to eq(previous.id)
      expect(previous.reload).to have_attributes(status: 'failed', active_run_id: nil)
    end
  end
end

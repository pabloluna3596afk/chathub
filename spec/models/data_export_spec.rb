require 'rails_helper'

RSpec.describe DataExport do
  let(:account) { create(:account) }
  let(:requester) { create(:user, account: account, role: :administrator) }
  let(:export) do
    described_class.create!(account: account, initiated_by: requester, name: 'Contacts', export_options: { column_names: ['name'] },
                            active_run_id: SecureRandom.uuid)
  end

  before { account.enable_features!('customer_data_export') }

  it 'rechecks plan, role and membership before permitting access' do
    expect(export.requester_authorized?).to be(true)
    account.disable_features!('customer_data_export')
    expect(export.requester_authorized?).to be(false)
    account.enable_features!('customer_data_export')
    requester.account_users.find_by!(account: account).destroy!
    expect(export).not_to be_requester_authorized
  end

  it 'allows a stalled run to be retried without depending on the imports module' do
    expect(export).not_to be_retryable
    travel 16.minutes do
      expect(export.reload).to be_stalled
      expect(export).to be_retryable
    end
  end

  it 'bounds an issued private URL by both five minutes and the remaining retention time' do
    export.update!(status: :completed, completed_at: 30.days.ago + 2.minutes)
    expect(export.download_expires_in).to be_between(119, 120)
    expect(export).not_to be_downloadable
    export.export_file.attach(io: StringIO.new('rows'), filename: 'contacts.csv')
    expect(export).to be_downloadable
    travel_to(export.expires_at, with_usec: true) do
      expect(export).to be_expired
      expect(export.download_expires_in).to eq(0)
      expect(export).not_to be_downloadable
    end
  end
end

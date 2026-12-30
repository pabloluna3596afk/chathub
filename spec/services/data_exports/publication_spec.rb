require 'rails_helper'

RSpec.describe DataExports::Publication do
  let(:account) { create(:account) }
  let(:requester) { create(:user, account: account, role: :administrator) }
  let(:run_id) { SecureRandom.uuid }
  let(:export) do
    account.data_exports.create!(name: 'Contacts', export_options: { column_names: ['name'] }, initiated_by: requester,
                                 active_run_id: run_id, status: :processing, total_records: 1, processed_records: 1)
  end
  let(:publisher) { described_class.new(export, run_id) }

  before { account.enable_features!('customer_data_export') }

  it 'publishes once and preserves the completion event with a revocable download URL' do
    expect do
      expect(publisher.publish!(StringIO.new("name\nAda\n"), 'contacts.csv', 'text/csv')).to be(true)
    end.to have_enqueued_job(DataExports::NotificationJob).with(export)
    expect(DataExports::ExpireJob).to have_been_enqueued.with(export.id).at(export.reload.expires_at)
    expect(ActionCableBroadcastJob).to have_been_enqueued.with(
      [requester.pubsub_token], 'export.completed',
      hash_including(account_id: account.id, resource: 'contacts', format: 'csv', data_export_id: export.id,
                     download_url: a_string_including("/data_exports/#{export.id}/file?token="))
    )
    expect(export.export_file.download).to eq("name\nAda\n")
    expect(publisher.publish!(StringIO.new('duplicate'), 'contacts.csv', 'text/csv')).to be(false)
  end

  it 'rejects publication on public storage' do
    export
    allow(ActiveStorage::Blob.service).to receive(:public?).and_return(true)
    expect do
      publisher.publish!(StringIO.new('private'), 'contacts.csv', 'text/csv')
    end.to raise_error(ArgumentError, 'Exports require private storage.')
    expect(export.export_file).not_to be_attached
  end

  it 'rechecks permission after upload and leaves the candidate available for effective orphan cleanup' do
    export
    uploaded = nil
    allow(ActiveStorage::Blob).to receive(:create_and_upload!).and_wrap_original do |original, **kwargs|
      uploaded = original.call(**kwargs)
      account.account_users.find_by!(user: requester).update!(role: :agent)
      uploaded
    end
    expect { publisher.publish!(StringIO.new('private'), 'contacts.csv', 'text/csv') }.to raise_error(Pundit::NotAuthorizedError)
    expect(export.reload.export_file).not_to be_attached
    expect(DataExports::UnattachedFileJob).to have_been_enqueued.with(export.id, run_id, uploaded.key).at(:no_wait)
    expect(ActionCableBroadcastJob).not_to have_been_enqueued

    export.update!(status: :failed, completed_at: Time.current)
    DataExports::UnattachedFileJob.perform_now(export.id, run_id, uploaded.key)
    expect(uploaded.service.exist?(uploaded.key)).to be(false)
    expect(ActiveStorage::Blob.exists?(key: uploaded.key)).to be(false)
  end

  it 'rejects a candidate whose run was replaced during upload' do
    export
    allow(ActiveStorage::Blob).to receive(:create_and_upload!).and_wrap_original do |original, **kwargs|
      original.call(**kwargs).tap { export.update!(active_run_id: SecureRandom.uuid) }
    end
    expect(publisher.publish!(StringIO.new('stale'), 'contacts.csv', 'text/csv')).to be(false)
    expect(export.reload.export_file).not_to be_attached
  end

  it 'rechecks authorization and bounds issued URLs independently of housekeeping' do
    publisher.publish!(StringIO.new('private'), 'contacts.csv', 'text/csv')
    expect(DataExports::DownloadUrl.call(export)).to include("/data_exports/#{export.id}/file?token=")
    travel_to(export.expires_at - 20.seconds) { expect(export.download_expires_in).to be_between(19, 21) }
    travel_to(export.expires_at + 1.second) do
      expect { DataExports::DownloadUrl.call(export) }.to raise_error(ActiveRecord::RecordNotFound)
    end
    account.account_users.find_by!(user: requester).update!(role: :agent)
    expect { DataExports::DownloadUrl.call(export.reload) }.to raise_error(Pundit::NotAuthorizedError)
  end
end

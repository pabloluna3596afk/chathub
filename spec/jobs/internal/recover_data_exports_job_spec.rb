require 'rails_helper'

RSpec.describe Internal::RecoverDataExportsJob do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:export) do
    DataExport.create!(account: account, initiated_by: admin, data_type: 'conversations', name: 'Export',
                       active_run_id: SecureRandom.uuid, export_options: { columns: ['display_id'] })
  end

  before { account.enable_features!('customer_data_export') }

  it 'recovers lost dispatches but leaves a healthy run alone' do
    export
    described_class.perform_now
    expect(DataExports::ConversationsJob).not_to have_been_enqueued
    export.update!(updated_at: 6.minutes.ago)
    described_class.perform_now
    expect(DataExports::ConversationsJob).to have_been_enqueued.with(export, export.active_run_id)
    expect(export.reload).to be_pending
  end

  it 'fails an abandoned worker before releasing its fragments' do
    export.update!(status: :processing, updated_at: 2.days.ago)
    described_class.perform_now
    expect(export.reload).to have_attributes(status: 'failed', error_message: I18n.t('data_exports.errors.failed'))
    expect(DataExports::CleanupJob).to have_been_enqueued.with(export.id, export.active_run_id)
    expect(DataExports::ConversationsJob).not_to have_been_enqueued
  end

  it 'sweeps expired artifacts when the scheduled deletion job was lost' do
    export.update!(status: :completed, completed_at: 31.days.ago)
    described_class.perform_now
    expect(DataExports::ExpireJob).to have_been_enqueued.with(export.id)
    export.update!(artifacts_expired_at: Time.current)
    clear_enqueued_jobs
    described_class.perform_now
    expect(DataExports::ExpireJob).not_to have_been_enqueued
  end

  it 'redispatches pending contacts but does not run a second writer for processing contacts' do
    export.update!(data_type: 'contacts', updated_at: 6.minutes.ago)
    described_class.perform_now
    expect(DataExports::ContactsJob).to have_been_enqueued.with(export, export.active_run_id)
    clear_enqueued_jobs
    export.update!(status: :processing, updated_at: 6.minutes.ago)
    described_class.perform_now
    expect(DataExports::ContactsJob).not_to have_been_enqueued
  end
end

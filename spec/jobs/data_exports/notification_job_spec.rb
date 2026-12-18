require 'rails_helper'

RSpec.describe DataExports::NotificationJob do
  let(:account) { create(:account) }
  let(:requester) { create(:user, account: account, role: :administrator) }
  let(:export) do
    DataExport.create!(account: account, initiated_by: requester, name: 'Contacts', status: :completed, completed_at: Time.current,
                       export_options: { column_names: ['name'] }, export_file: { io: StringIO.new('private'), filename: 'contacts.csv' })
  end
  let(:mailer) { instance_double(AdministratorNotifications::AccountNotificationMailer) }
  let(:delivery) { instance_double(ActionMailer::MessageDelivery, deliver_now: Mail::Message.new) }

  before do
    account.enable_features!('customer_data_export')
    allow(AdministratorNotifications::AccountNotificationMailer).to receive(:with).with(account: account).and_return(mailer)
  end

  it 'uses the branded mailer with an authorized app page and sends once' do
    url = "#{ENV.fetch('FRONTEND_URL')}/app/accounts/#{account.id}/settings/data/exports/#{export.id}"
    expect(mailer).to receive(:contact_export_complete).with(url, requester.email).once.and_return(delivery)
    described_class.perform_now(export)
    expect(export.reload.notification_sent_at).to be_present
    described_class.perform_now(export)
  end

  it 'does not mail a requester whose membership was revoked' do
    export
    account.account_users.find_by!(user: requester).destroy!
    expect(mailer).not_to receive(:contact_export_complete)
    described_class.perform_now(export.reload)
    expect(export.notification_sent_at).to be_nil
  end
end

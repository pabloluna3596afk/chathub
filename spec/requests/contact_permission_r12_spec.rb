require 'rails_helper'

RSpec.describe 'Contact permission outputs', type: :request do
  let(:account) { create(:account, settings: { agent_contact_visibility: 'all', agent_contact_export: true }) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, email: 'private@local.test', phone_number: '+593991234567') }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:export) do
    account.data_exports.create!(name: 'Contacts', initiated_by: agent, status: :completed, completed_at: Time.current,
                                 export_options: { column_names: ['email'] })
  end

  before do
    account.enable_features!('customer_data_export')
  end

  describe 'R12' do
    it 'blocks historical contact blob redirects and proxies without purging files' do
      account.contacts_export.attach(io: StringIO.new(contact.email), filename: 'contacts.csv')
      blob = account.contacts_export.blob
      get Rails.application.routes.url_helpers.rails_blob_path(blob, only_path: true)
      expect(response).to have_http_status(:not_found)
      get Rails.application.routes.url_helpers.rails_storage_proxy_path(blob, only_path: true)
      expect(response).to have_http_status(:not_found)
      expect(blob.download).to eq(contact.email)
    end

    it 'blocks new contact export blobs and their disk URLs' do
      export.export_file.attach(io: StringIO.new(contact.email), filename: 'contacts.csv')
      blob = export.export_file.blob
      direct_url = ActiveStorage::Current.set(url_options: { host: 'http://www.example.com' }) { blob.url }
      get direct_url
      expect(response).to have_http_status(:not_found)
      get Rails.application.routes.url_helpers.rails_blob_path(blob, only_path: true)
      expect(response).to have_http_status(:not_found)
      expect(blob.download).to eq(contact.email)
    end

    it 'keeps ordinary attachments readable' do
      contact.avatar.attach(io: StringIO.new('ordinary'), filename: 'avatar.png', content_type: 'image/png')
      get Rails.application.routes.url_helpers.rails_blob_path(contact.avatar, only_path: true)
      expect(response).to have_http_status(:redirect)
      follow_redirect!
      expect(response).to have_http_status(:ok)
      expect(response.body).to eq('ordinary')
    end
  end
end

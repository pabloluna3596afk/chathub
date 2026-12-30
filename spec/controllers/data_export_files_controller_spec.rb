require 'rails_helper'

RSpec.describe 'Contact export files', type: :request do
  let(:account) { create(:account, settings: { agent_contact_visibility: 'inbox', agent_contact_export: true }) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let!(:contact) { create(:contact, account: account, email: 'export@local.test', assigned_agent: agent) }
  let(:selection) { DataExports::ContactSelection.new(account: account, user: agent, options: {}) }
  let(:export) do
    account.data_exports.create!(name: 'Contacts', initiated_by: agent, status: :completed, completed_at: Time.current,
                                 export_options: { column_names: ['email'], contact_selection_max_id: contact.id,
                                                   contact_visibility_signature: selection.visibility_signature })
  end

  before do
    account.enable_features!('customer_data_export')
    export.export_file.attach(io: StringIO.new("email\nexport@local.test\n"), filename: 'contacts.csv', content_type: 'text/csv')
  end

  it 'streams the private file through an expiring signed URL' do
    url = DataExports::DownloadUrl.call(export, host: 'http://www.example.com')
    get url, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.body).to eq("email\nexport@local.test\n")
    expect(response.headers['Cache-Control']).to include('no-store')
  end

  it 'opens a contact export generated today by an administrator' do
    admin = create(:user, account: account, role: :administrator)
    export = self.export.dup
    export.initiated_by = admin
    export.save!
    export.export_file.attach(self.export.export_file.blob)
    get DataExports::DownloadUrl.call(export, host: 'http://www.example.com'), headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(contact.email)
  end

  it 'revokes a URL already issued when the member loses a contact' do
    url = DataExports::DownloadUrl.call(export, host: 'http://www.example.com')
    contact.update!(assigned_agent: nil)
    get url
    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include(contact.email)
  end

  it 'revokes a URL already issued when downloads are disabled' do
    url = DataExports::DownloadUrl.call(export, host: 'http://www.example.com')
    account.update!(settings: { agent_contact_visibility: 'inbox', agent_contact_export: false })
    get url
    expect(response).to have_http_status(:not_found)
  end

  it 'rejects an expired URL' do
    url = DataExports::DownloadUrl.call(export, host: 'http://www.example.com')
    travel 6.minutes do
      get url
      expect(response).to have_http_status(:not_found)
    end
  end

  it 'rejects a tampered token and a missing token' do
    get data_export_file_path(export.id, token: 'invalid')
    expect(response).to have_http_status(:not_found)
    get data_export_file_path(export.id)
    expect(response).to have_http_status(:not_found)
  end
end

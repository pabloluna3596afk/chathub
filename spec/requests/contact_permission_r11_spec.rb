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

  describe 'R11' do
    before do
      export.export_file.attach(io: StringIO.new("email\n#{contact.email}\n"), filename: 'contacts.csv', content_type: 'text/csv')
    end

    it 'accepts the requester browser credentials' do
      cookies['cw_d_session_info'] = agent.create_new_auth_token.to_json
      get DataExports::DownloadUrl.call(export, host: 'http://www.example.com')
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(contact.email)
    end

    it 'takes an anonymous reader through the existing authenticated history page' do
      get DataExports::DownloadUrl.call(export, host: 'http://www.example.com')
      expect(response).to redirect_to("/app/accounts/#{account.id}/settings/data/exports/#{export.id}")
      expect(response.body).not_to include(contact.email)
    end

    it 'denies another user in the same account' do
      get DataExports::DownloadUrl.call(export, host: 'http://www.example.com'), headers: admin.create_new_auth_token
      expect(response).to have_http_status(:not_found)
    end

    it 'denies a user from another account' do
      outsider = create(:user, role: :administrator)
      get DataExports::DownloadUrl.call(export, host: 'http://www.example.com'), headers: outsider.create_new_auth_token
      expect(response).to have_http_status(:not_found)
    end

    it 'protects conversation files through the same route' do
      export = self.export.dup
      export.assign_attributes(initiated_by: admin, data_type: 'conversations')
      export.save!
      export.export_file.attach(self.export.export_file.blob)
      url = DataExports::DownloadUrl.call(export, host: 'http://www.example.com')
      expect(URI.parse(url).path).to eq("/data_exports/#{export.id}/file")
      get url, headers: admin.create_new_auth_token
      expect(response).to have_http_status(:ok)
      get url, headers: agent.create_new_auth_token
      expect(response).to have_http_status(:not_found)
    end
  end
end
